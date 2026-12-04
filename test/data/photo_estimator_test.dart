import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:overload/data/photo_estimator.dart';

void main() {
  test('catalog matches use trusted values; others keep the AI estimate', () {
    final e = PhotoEstimator.parse({
      'items': [
        {
          'arabic_name': 'دجاج مشوي',
          'name': 'Grilled chicken',
          'catalog_name': 'Chicken breast, cooked',
          'grams': 182.4,
          'kcal_per_100g': 999, // ignored: catalog wins
          'protein_per_100g': 1,
          'carbs_per_100g': 0,
          'fat_per_100g': 0,
        },
        {
          'name': 'Garlic sauce (toum)',
          'catalog_name': '',
          'grams': 30,
          'kcal_per_100g': 600,
          'protein_per_100g': 1,
          'carbs_per_100g': 5,
          'fat_per_100g': 65,
        },
        {'name': 'Nothing', 'catalog_name': '', 'grams': 0},
      ],
      'note': 'Oil in the sauce is hard to judge.',
    });
    expect(e.items, hasLength(2));
    expect(e.items[0].fromCatalog, isTrue);
    expect(e.items[0].food.per100g.kcal, 165);
    expect(e.items[0].grams, 182);
    expect(e.items[0].arabicName, 'دجاج مشوي');
    expect(e.items[1].arabicName, isEmpty);
    expect(e.items[1].fromCatalog, isFalse);
    expect(e.items[1].food.estimate, isTrue);
    expect(e.items[1].food.per100g.fat, 65);
    expect(e.note, contains('Oil'));
  });

  test('server errors become plain-language messages', () async {
    Future<String> failWith(int status, String error) async {
      final est = PhotoEstimator(
        endpoint: 'https://example.test/fn',
        client: MockClient(
          (_) async => http.Response(jsonEncode({'error': error}), status),
        ),
      );
      try {
        await est.estimate([(bytes: Uint8List(3), mime: 'image/jpeg')], code: 'x');
        return 'no error';
      } on PhotoEstimateException catch (e) {
        return e.message;
      }
    }

    expect(await failWith(401, 'bad_code'), contains('invite code'));
    expect(await failWith(429, 'quota_day'), contains('resets at'));
    expect(await failWith(429, 'rate_limited'), contains('Wait a minute'));
    expect(await failWith(429, 'quota'), contains('Wait a minute')); // old server
    expect(await failWith(502, 'ai_failed'), contains('Try again'));
  });

  test('sends the photo, code and catalog names', () async {
    late Map<String, dynamic> sent;
    final est = PhotoEstimator(
      endpoint: 'https://example.test/fn',
      client: MockClient((req) async {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'items': [], 'note': ''}), 200);
      }),
    );
    await est.estimate([(bytes: Uint8List.fromList([1, 2, 3]), mime: 'image/jpeg')], code: 'PPL');
    expect(sent['code'], 'PPL');
    expect(sent['images'], [
      {'data': base64Encode([1, 2, 3]), 'mime': 'image/jpeg'},
    ]);
    expect((sent['catalog'] as List), contains('Hummus'));
    expect(sent.containsKey('hint'), isFalse);

    final one = (bytes: Uint8List(1), mime: 'image/png');
    await est.estimate(List.filled(6, one), code: 'PPL', hint: ' سبانخ بزيت ');
    expect(sent['hint'], 'سبانخ بزيت');
    expect(sent['images'], hasLength(PhotoEstimator.maxPhotos)); // capped
  });

  test('daily limit resets at midnight US Pacific', () {
    // Winter (PST, UTC-8): 4 Dec 2026 12:00 UTC → reset 5 Dec 08:00 UTC.
    expect(
      PhotoEstimator.dailyReset(DateTime.utc(2026, 12, 4, 12)).toUtc(),
      DateTime.utc(2026, 12, 5, 8),
    );
    // Summer (PDT, UTC-7): 1 Jul 2026 03:00 UTC is still 30 Jun in California.
    expect(
      PhotoEstimator.dailyReset(DateTime.utc(2026, 7, 1, 3)).toUtc(),
      DateTime.utc(2026, 7, 1, 7),
    );
  });

  test('without an endpoint the feature is unavailable', () {
    expect(PhotoEstimator(endpoint: '').available, isFalse);
  });
}
