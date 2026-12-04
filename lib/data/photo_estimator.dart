import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../domain/nutrition.dart';
import 'food_catalog.dart';

/// One picture of the meal, already resized on the phone.
typedef MealPhoto = ({Uint8List bytes, String mime});

/// One food found in a photo: what it is, and how much.
class PhotoItem {
  const PhotoItem({required this.food, required this.grams, this.arabicName = ''});

  /// What the AI thinks a Syrian would call it; shown so a wrong guess is
  /// obvious at a glance.
  final String arabicName;

  /// A built-in food when the AI matched the catalog (trusted values),
  /// otherwise the AI's own per-100 g estimate.
  final Food food;
  final double grams;

  bool get fromCatalog => food.ref.startsWith('b:');
}

class PhotoEstimate {
  const PhotoEstimate({required this.items, required this.note});

  final List<PhotoItem> items;
  final String note;
}

/// A failure with a message written for the person holding the phone.
class PhotoEstimateException implements Exception {
  const PhotoEstimateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sends a photo to the Overload server, which asks Gemini what's on the
/// plate. The values used for logging come from the built-in catalog
/// whenever the AI's guess matches a catalog food; the AI only says
/// *what* and *how much*.
class PhotoEstimator {
  PhotoEstimator({required String endpoint, http.Client? client})
    : _endpoint = endpoint,
      _client = client ?? http.Client();

  final String _endpoint;
  final http.Client _client;

  bool get available => _endpoint.isNotEmpty;

  /// Most photos sent at once: one meal, a few plates.
  static const maxPhotos = 4;

  Future<PhotoEstimate> estimate(
    List<MealPhoto> photos, {
    required String code,
    String hint = '',
  }) async {
    if (!available) {
      throw const PhotoEstimateException('Photo estimates are not set up in this build.');
    }
    final http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              'images': [
                for (final p in photos.take(maxPhotos))
                  {'data': base64Encode(p.bytes), 'mime': p.mime},
              ],
              // What the person says the food is; any language.
              if (hint.trim().isNotEmpty) 'hint': hint.trim(),
              'catalog': [for (final f in foodCatalog) f.name],
            }),
          )
          // Full-thinking answers take about a minute; leave room.
          .timeout(const Duration(seconds: 120));
    } on TimeoutException {
      throw const PhotoEstimateException(
        'That took too long. Try again, or log by hand.',
      );
    } on Exception {
      throw const PhotoEstimateException(
        'No connection. The photo estimate needs internet — you can still search and log by hand.',
      );
    }
    Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } on Object {
      body = const {};
    }
    if (res.statusCode != 200) {
      throw PhotoEstimateException(switch (body['error']) {
        'bad_code' => 'Wrong invite code. Check it in Settings.',
        'quota_day' =>
          'Today\'s free photo limit is used up. It resets at '
              '${DateFormat.jm().format(dailyReset(DateTime.now()))} — log by hand until then.',
        'rate_limited' || 'quota' =>
          'Too many photos in a short time for the free limit. Wait a minute, then try again.',
        'busy' => 'The AI is busy right now. Try again in a minute.',
        'bad_image' => 'That image could not be read. Try another photo.',
        'server_not_configured' =>
          'The photo server isn\'t finished setting up yet. Log by hand for now.',
        _ => 'The estimate failed. Try again, or log by hand.',
      });
    }
    return parse(body);
  }

  /// When Google's free daily limit resets, in the phone's local time:
  /// midnight US Pacific (UTC-8, or UTC-7 during US daylight time).
  static DateTime dailyReset(DateTime now) {
    final utc = now.toUtc();
    bool usDaylight(DateTime d) {
      // Second Sunday of March to first Sunday of November.
      DateTime nthSunday(int month, int n) {
        final first = DateTime.utc(d.year, month);
        return first.add(Duration(days: (7 - first.weekday) % 7 + 7 * (n - 1)));
      }

      return !d.isBefore(nthSunday(3, 2)) && d.isBefore(nthSunday(11, 1));
    }

    final offset = usDaylight(utc) ? 7 : 8;
    final pacific = utc.subtract(Duration(hours: offset));
    final nextMidnight = DateTime.utc(pacific.year, pacific.month, pacific.day + 1);
    return nextMidnight.add(Duration(hours: offset)).toLocal();
  }

  /// Turns the server's answer into items; pure, so it is unit-tested.
  static PhotoEstimate parse(Map<String, dynamic> body) {
    final byName = {for (final f in foodCatalog) f.name.toLowerCase(): f};
    final items = <PhotoItem>[];
    for (final raw in (body['items'] as List? ?? const [])) {
      if (raw is! Map) continue;
      double n(String k) => (raw[k] as num?)?.toDouble() ?? 0;
      final grams = n('grams');
      if (grams <= 0) continue;
      final match = byName[(raw['catalog_name'] as String? ?? '').toLowerCase().trim()];
      final name = (raw['name'] as String? ?? 'Food').trim();
      items.add(
        PhotoItem(
          grams: grams.roundToDouble(),
          arabicName: (raw['arabic_name'] as String? ?? '').trim(),
          food: match ??
              Food(
                ref: 'ai:${name.toLowerCase()}',
                name: name,
                per100g: Macros(
                  kcal: n('kcal_per_100g'),
                  protein: n('protein_per_100g'),
                  carbs: n('carbs_per_100g'),
                  fat: n('fat_per_100g'),
                ),
                estimate: true,
              ),
        ),
      );
    }
    return PhotoEstimate(items: items, note: (body['note'] as String? ?? '').trim());
  }
}
