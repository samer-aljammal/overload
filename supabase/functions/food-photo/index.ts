// Overload: photo → food estimate, via Gemini's free tier.
//
// The app never holds the Gemini key. It sends a photo plus an invite code
// here; this function checks the code, asks Gemini what is on the plate and
// roughly how much, and returns a list the app shows for the user to
// correct before anything is logged.
//
// Secrets (Supabase dashboard → Edge Functions → Secrets):
//   GEMINI_API_KEY  the free key from Google AI Studio (never in the app)
//   INVITE_CODE     what friends type in the app's Settings, e.g. PPL2026
//   GEMINI_MODELS   optional, comma-separated, tried in order on quota errors
//
// Deploy with "Verify JWT" OFF: the invite code is the gate, so the app
// needs no Supabase key.

const API = "https://generativelanguage.googleapis.com/v1beta/interactions";
const API_REVISION = "2026-05-20";
const DEFAULT_MODELS = "gemini-3.8-flash,gemini-3.5-flash-lite";
const MAX_IMAGE_BASE64 = 6_000_000; // all photos together; the app sends ~200 KB each
const MAX_PHOTOS = 4;

type Photo = { data: string; mime: string };

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

/** Compares without leaking where the strings differ through timing. */
function sameCode(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

const schema = {
  type: "object",
  properties: {
    items: {
      type: "array",
      description: "Each distinct food or drink visible, largest portion first.",
      items: {
        type: "object",
        properties: {
          arabic_name: {
            type: "string",
            description: "What a Syrian would call it, in Arabic script, e.g. صفيحة دجاج.",
          },
          name: {
            type: "string",
            description: "Short English name, e.g. 'Rice, white, cooked'.",
          },
          catalog_name: {
            type: "string",
            description:
              "Exact name from the provided catalog if one clearly matches, otherwise an empty string.",
          },
          grams: {
            type: "number",
            description: "Estimated edible weight in grams of this portion.",
          },
          kcal_per_100g: { type: "number" },
          protein_per_100g: { type: "number" },
          carbs_per_100g: { type: "number" },
          fat_per_100g: { type: "number" },
        },
        required: [
          "arabic_name",
          "name",
          "catalog_name",
          "grams",
          "kcal_per_100g",
          "protein_per_100g",
          "carbs_per_100g",
          "fat_per_100g",
        ],
      },
    },
    note: {
      type: "string",
      description:
        "One short sentence on what makes the estimate uncertain (hidden oil, sauce, portion depth), or empty.",
    },
  },
  required: ["items", "note"],
};

function prompt(catalog: string[], hint: string, photos: number): string {
  return [
    "You estimate food from a photo for a calorie and protein log.",
    ...(photos > 1
      ? [
        `There are ${photos} photos of ONE meal (different plates or angles). List every food`,
        "across all of them, but count a food only once if it appears in more than one photo.",
      ]
      : []),
    "List each distinct food or drink you can see. For each, estimate the edible weight in grams",
    "from visual cues (plate size ~26 cm, cutlery, hand, container). Give typical values per 100 g",
    "for the food as prepared (cooked weight for cooked food). Include visible oil or sauce in the",
    "dish's values. Syrian and Arabic dishes are common: name them as such (e.g. 'Chicken shawarma",
    "sandwich', 'Mujaddara'). First decide what the dish is the way a Syrian would name it",
    "(arabic_name), and only then look at the catalog. Syrian bakery items differ: sfiha (صفيحة) is",
    "a small open flat pie with minced meat or chicken spread on top; fatayer are closed triangles;",
    "manakish are larger open flatbreads; a shawarma sandwich is a rolled wrap with sliced meat inside.",
    "Cooked leafy greens look alike: spinach in oil (sabanekh bi zeit) has",
    "whole or roughly chopped leaves and is fairly dry; molokhia is finely minced and soupy. Never",
    "add an ingredient you cannot see (no meat unless meat is visible).",
    "Set catalog_name only when the catalog entry is the SAME dish, including its main ingredients;",
    "a similar dish is not a match (leave it empty and give your own values). Catalog:",
    catalog.slice(0, 400).join("; "),
    ...(hint
      ? [
        `The person eating says this is: "${hint}". Treat that as true for what the food is`,
        "(it may be in Arabic; name items in English), and estimate the amounts from the photo.",
      ]
      : []),
    "If the photo shows no food, return an empty items list and say so in note.",
  ].join("\n");
}

async function askGemini(
  model: string,
  key: string,
  images: Photo[],
  catalog: string[],
  hint: string,
): Promise<Response> {
  return await fetch(API, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-goog-api-key": key,
      "Api-Revision": API_REVISION,
    },
    body: JSON.stringify({
      model,
      store: false, // don't keep people's meal photos on Google's side
      input: [
        { type: "text", text: prompt(catalog, hint, images.length) },
        ...images.map((p) => ({ type: "image", data: p.data, mime_type: p.mime })),
      ],
      response_format: {
        type: "text",
        mime_type: "application/json",
        schema,
      },
    }),
  });
}

function outputText(body: any): string | null {
  for (const step of body?.steps ?? []) {
    if (step?.type !== "model_output") continue;
    for (const c of step.content ?? []) {
      if (c?.type === "text" && typeof c.text === "string") return c.text;
    }
  }
  return null;
}

const num = (v: unknown) =>
  typeof v === "number" && isFinite(v) && v >= 0 ? v : 0;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  const key = Deno.env.get("GEMINI_API_KEY");
  const invite = Deno.env.get("INVITE_CODE");
  if (!key || !invite) return json({ error: "server_not_configured" }, 500);

  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const code = String(body?.code ?? "").trim();
  if (!code || !sameCode(code, invite)) return json({ error: "bad_code" }, 401);

  // Several photos of one meal (`images`), or the older single `image`.
  const images: Photo[] = (Array.isArray(body?.images)
    ? body.images
    : [{ data: body?.image, mime: body?.mime }])
    .slice(0, MAX_PHOTOS)
    .map((p: any) => ({ data: String(p?.data ?? ""), mime: String(p?.mime ?? "image/jpeg") }));
  if (
    images.length === 0 ||
    images.some((p) => !p.data || !p.mime.startsWith("image/")) ||
    images.reduce((n, p) => n + p.data.length, 0) > MAX_IMAGE_BASE64
  ) {
    return json({ error: "bad_image" }, 400);
  }
  const catalog: string[] = Array.isArray(body?.catalog)
    ? body.catalog.filter((s: unknown) => typeof s === "string").slice(0, 400)
    : [];
  // Quotes and newlines removed so the hint can't break out of its sentence.
  const hint = String(body?.hint ?? "").replace(/["\n\r]/g, " ").trim().slice(0, 120);

  const models = (Deno.env.get("GEMINI_MODELS") ?? DEFAULT_MODELS)
    .split(",")
    .map((m) => m.trim())
    .filter(Boolean);

  const started = Date.now();
  let lastStatus = 0;
  let dailyHits = 0; // models whose free requests-per-day are used up
  for (const model of models) {
    const res = await askGemini(model, key, images, catalog, hint);
    lastStatus = res.status;
    // Free-tier quota or overload: try the next (lighter) model.
    if (res.status === 429 || res.status === 503) {
      // Google names the limit that was hit (per minute or per day).
      const detail = (await res.text()).slice(0, 4000);
      if (/PerDay/i.test(detail)) dailyHits++;
      console.warn("limited", model, res.status, detail.match(/quotaId[^,}]*/)?.[0] ?? "");
      continue;
    }
    if (!res.ok) {
      console.error("gemini", model, res.status, (await res.text()).slice(0, 500));
      return json({ error: "ai_failed" }, 502);
    }
    const text = outputText(await res.json());
    if (!text) return json({ error: "ai_empty" }, 502);
    let parsed: any;
    try {
      parsed = JSON.parse(text);
    } catch {
      return json({ error: "ai_bad_json" }, 502);
    }
    const items = (parsed?.items ?? []).slice(0, 12).map((i: any) => ({
      arabic_name: String(i?.arabic_name ?? "").slice(0, 60),
      name: String(i?.name ?? "Food").slice(0, 80),
      catalog_name: String(i?.catalog_name ?? "").slice(0, 80),
      grams: Math.min(num(i?.grams), 3000),
      kcal_per_100g: Math.min(num(i?.kcal_per_100g), 950),
      protein_per_100g: Math.min(num(i?.protein_per_100g), 100),
      carbs_per_100g: Math.min(num(i?.carbs_per_100g), 100),
      fat_per_100g: Math.min(num(i?.fat_per_100g), 100),
    }));
    // Which model answered and how long it took; no food or photo data.
    console.log("estimate", model, Date.now() - started, "ms");
    return json({ items, note: String(parsed?.note ?? "").slice(0, 200), model });
  }
  return json({
    error: dailyHits === models.length
      ? "quota_day"
      : lastStatus === 429
      ? "rate_limited"
      : "busy",
  }, 429);
});
