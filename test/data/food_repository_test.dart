import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overload/core/database/app_database.dart';
import 'package:overload/data/backup_service.dart';
import 'package:overload/data/food_catalog.dart';
import 'package:overload/data/food_repository.dart';
import 'package:overload/domain/nutrition.dart';

void main() {
  late AppDatabase db;
  late FoodRepository repo;
  final today = DateTime(2026, 12, 3, 13);

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    repo = FoodRepository(db, clock: () => today);
  });

  tearDown(() => db.close());

  Food byRef(String ref) => foodCatalog.firstWhere((f) => f.ref == ref);

  test('a portion scales the per-100 g values', () {
    final m = byRef('b:chicken_breast_cooked').per100g.forGrams(200);
    expect(m.kcal, 330);
    expect(m.protein, 62);
  });

  test('logged portions add up per day; other days stay separate', () async {
    await repo.logFood(byRef('b:chicken_breast_cooked'), 200, today);
    await repo.logFood(byRef('b:rice_white_cooked'), 150, today);
    await repo.logFood(byRef('b:egg'), 100, today.subtract(const Duration(days: 1)));

    final entries = await repo.watchDay(today).first;
    expect(entries.map((e) => e.name), ['Chicken breast, cooked', 'Rice, white, cooked']);
    final total = Macros.sum(entries.map((e) => e.macros));
    expect(total.kcal, closeTo(330 + 195, 0.01));
    expect(total.protein, closeTo(62 + 4.05, 0.01));

    final daily = await repo.watchDailyTotals(until: today, days: 7).first;
    expect(daily.keys, hasLength(2));
  });

  test('editing grams recalculates from the stored values', () async {
    await repo.logFood(byRef('b:oats'), 40, today);
    final e = (await repo.watchDay(today).first).single;
    await repo.updateGrams(e, 80);
    final after = (await repo.watchDay(today).first).single;
    expect(after.grams, 80);
    expect(after.macros.kcal, closeTo(389 * 0.8, 0.01));
  });

  test('recent foods are unique, newest first', () async {
    var clock = today;
    repo = FoodRepository(db, clock: () => clock);
    for (final ref in ['b:egg', 'b:oats', 'b:egg', 'b:banana']) {
      await repo.logFood(byRef(ref), 50, clock);
      clock = clock.add(const Duration(minutes: 5));
    }
    final recent = await repo.recent();
    expect(recent.map((e) => e.foodRef), ['b:banana', 'b:egg', 'b:oats']);
  });

  test('custom foods are searchable and come first among equals', () async {
    await repo.createFood(
      name: 'My protein bar',
      per100g: const Macros(kcal: 380, protein: 33, carbs: 35, fat: 12),
      servingGrams: 60,
      servingName: 'bar',
    );
    final all = await repo.watchAllFoods().first;
    final hits = FoodSearch.search(all, 'protein');
    expect(hits.first.name, 'My protein bar');
    expect(hits.any((f) => f.name == 'Whey protein powder'), isTrue);
  });

  test('a saved meal logs all its items at once', () async {
    await repo.saveMeal('Breakfast', [
      SavedMealItem(
        name: 'Egg, whole',
        foodRef: 'b:egg',
        grams: 200,
        per100g: byRef('b:egg').per100g,
      ),
      SavedMealItem(
        name: 'Arabic bread (pita), white',
        foodRef: 'b:arabic_bread',
        grams: 120,
        per100g: byRef('b:arabic_bread').per100g,
      ),
    ]);
    final meal = (await repo.watchMeals().first).single;
    expect(meal.items, hasLength(2));
    await repo.logMeal(meal, today);
    final entries = await repo.watchDay(today).first;
    expect(entries, hasLength(2));
    expect(
      Macros.sum(entries.map((e) => e.macros)).protein,
      closeTo(meal.macros.protein, 0.001),
    );
  });

  test('saving as a meal groups the foods into one card and keeps it reusable', () async {
    await repo.logFood(byRef('b:egg'), 100, today);
    await repo.logFood(byRef('b:banana'), 118, today);
    await repo.logFood(byRef('b:hummus'), 60, today);
    final day = await repo.watchDay(today).first;
    await repo.groupAsMeal(day.take(2).map((e) => e.id), ' Breakfast ');
    await repo.saveMeal('Breakfast', [
      for (final e in day.take(2))
        SavedMealItem(name: e.name, foodRef: e.foodRef, grams: e.grams, per100g: e.per100g),
    ]);

    final grouped = await repo.watchDay(today).first;
    expect(grouped.where((e) => e.meal == 'Breakfast'), hasLength(2));
    expect(grouped.where((e) => e.meal == null), hasLength(1));

    // Same name again replaces the saved meal instead of adding a second.
    await repo.saveMeal('breakfast', [
      SavedMealItem(name: 'Egg', foodRef: 'b:egg', grams: 50, per100g: byRef('b:egg').per100g),
    ]);
    final meals = await repo.watchMeals().first;
    expect(meals.single.items, hasLength(1));

    // Logging a saved meal later arrives as its own card.
    final tomorrow = today.add(const Duration(days: 1));
    await repo.logMeal(meals.single, tomorrow);
    expect((await repo.watchDay(tomorrow).first).single.meal, 'breakfast');

    await repo.ungroupMeal(today, 'Breakfast');
    expect((await repo.watchDay(today).first).every((e) => e.meal == null), isTrue);
  });

  test('upgrading a version-2 database keeps food entries, not in any meal', () async {
    final old = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE food_entries (id TEXT NOT NULL PRIMARY KEY, day INTEGER NOT NULL, '
            'logged_at INTEGER NOT NULL, name TEXT NOT NULL, food_ref TEXT, '
            'grams REAL NOT NULL, kcal REAL NOT NULL, protein REAL NOT NULL, '
            'carbs REAL NOT NULL, fat REAL NOT NULL, '
            'estimate INTEGER NOT NULL DEFAULT 0)',
          );
          final d = FoodRepository.dayOf(today).millisecondsSinceEpoch ~/ 1000;
          final at = today.millisecondsSinceEpoch ~/ 1000;
          raw.execute(
            "INSERT INTO food_entries VALUES ('f1', $d, $at, 'Egg', 'b:egg', 50, 72, 6, 0.4, 5, 0)",
          );
          raw.userVersion = 2;
        },
      ),
    );
    final r = FoodRepository(old, clock: () => today);
    final kept = await r.watchDay(today).first;
    expect(kept.single.name, 'Egg');
    expect(kept.single.meal, isNull);
    await r.groupAsMeal([kept.single.id], 'Breakfast');
    expect((await r.watchDay(today).first).single.meal, 'Breakfast');
    await old.close();
  });

  test('backups include the food log', () async {
    await repo.logFood(byRef('b:banana'), 118, today);
    await repo.saveMeal('Snack', [
      SavedMealItem(name: 'Banana', foodRef: 'b:banana', grams: 118, per100g: byRef('b:banana').per100g),
    ]);
    final backup = BackupService(db);
    final json = await backup.export();
    await backup.wipe();
    await backup.import(json);
    expect(await repo.watchDay(today).first, hasLength(1));
    expect((await repo.watchMeals().first).single.items, hasLength(1));
  });

  test('upgrading a version-1 database keeps old data and adds the food log', () async {
    final old = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE bodyweight_entries (id TEXT NOT NULL PRIMARY KEY, '
            'date INTEGER NOT NULL, weight REAL NOT NULL)',
          );
          raw.execute(
            "INSERT INTO bodyweight_entries VALUES ('w1', 1764000000, 78.5)",
          );
          raw.userVersion = 1;
        },
      ),
    );
    final weights = await old.select(old.bodyweightEntries).get();
    expect(weights.single.weight, 78.5);
    final r = FoodRepository(old, clock: () => today);
    await r.logFood(byRef('b:egg'), 50, today);
    expect(await r.watchDay(today).first, hasLength(1));
    await old.close();
  });

  group('catalog', () {
    test('refs are unique and values are sane', () {
      final refs = foodCatalog.map((f) => f.ref).toSet();
      expect(refs, hasLength(foodCatalog.length));
      for (final f in foodCatalog) {
        final m = f.per100g;
        // Energy roughly matches the macros (4/4/9 kcal per gram); a
        // typo in one number would break this.
        final fromMacros = m.protein * 4 + m.carbs * 4 + m.fat * 9;
        expect(
          (fromMacros - m.kcal).abs(),
          lessThan(m.kcal * 0.2 + 15),
          reason: f.name,
        );
        expect(m.protein + m.carbs + m.fat, lessThanOrEqualTo(100.5), reason: f.name);
      }
    });

    test('search finds foods the way people type them', () {
      final chick = FoodSearch.search(foodCatalog, 'chick').take(4).map((f) => f.name);
      expect(chick, contains('Chickpeas, cooked'));
      expect(chick.any((n) => n.startsWith('Chicken')), isTrue);
      expect(
        FoodSearch.search(foodCatalog, 'chicken cooked').map((f) => f.ref),
        contains('b:chicken_breast_cooked'),
      );
      expect(FoodSearch.search(foodCatalog, 'shawarma'), hasLength(3));
      expect(FoodSearch.search(foodCatalog, 'zzz'), isEmpty);
    });
  });

  test('suggested protein is 1.8 g per kg', () {
    expect(suggestedProtein(80), 144);
  });
}
