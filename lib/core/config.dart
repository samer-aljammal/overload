/// Where the photo-estimate function runs (a free Supabase Edge Function,
/// see supabase/functions/food-photo). Not a secret: without the invite
/// code it answers nothing. Empty means the photo feature is hidden.
const photoEndpoint = String.fromEnvironment(
  'PHOTO_ENDPOINT',
  defaultValue:
      'https://qhpkefhudrlugtgpebkl.supabase.co/functions/v1/food-photo',
);
