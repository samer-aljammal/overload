import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../domain/nutrition.dart';
import 'food_catalog.dart';

/// A logged portion, as the Food tab shows it.
class FoodEntry {
  const FoodEntry({
    required this.id,
    required this.day,
    required this.loggedAt,
    required this.name,
    required this.foodRef,
    required this.grams,
    required this.macros,
    required this.estimate,
    this.meal,
  });

  /// The meal card this belongs to on its day, e.g. "Breakfast".
  final String? meal;

  final String id;
  final DateTime day;
  final DateTime loggedAt;
  final String name;
  final String? foodRef;
  final double grams;
  final Macros macros;
  final bool estimate;

  /// Values per 100 g, recovered from the stored totals (for editing grams).
  Macros get per100g => grams <= 0 ? Macros.zero : macros * (100 / grams);
}

class SavedMealItem {
  const SavedMealItem({
    required this.name,
    required this.foodRef,
    required this.grams,
    required this.per100g,
    this.estimate = false,
  });

  final String name;
  final String? foodRef;
  final double grams;
  final Macros per100g;
  final bool estimate;

  Macros get macros => per100g.forGrams(grams);
}

class SavedMeal {
  const SavedMeal({required this.id, required this.name, required this.items});

  final String id;
  final String name;
  final List<SavedMealItem> items;

  Macros get macros => Macros.sum(items.map((i) => i.macros));
}

/// Food log, your own foods and saved meals.
class FoodRepository {
  FoodRepository(AppDatabase db, {DateTime Function()? clock})
    : _db = db,
      _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  static DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  // ---------------------------------------------------------------------
  // Foods
  // ---------------------------------------------------------------------

  Stream<List<Food>> watchCustomFoods() =>
      _db.select(_db.customFoods).watch().map((rows) => rows.map(_custom).toList());

  /// Built-in plus your own foods, for search.
  Stream<List<Food>> watchAllFoods() =>
      watchCustomFoods().map((custom) => [...custom, ...foodCatalog]);

  Food _custom(CustomFoodRow r) => Food(
    ref: 'c:${r.id}',
    name: r.name,
    per100g: Macros(kcal: r.kcal, protein: r.protein, carbs: r.carbs, fat: r.fat),
    servingGrams: r.servingGrams,
    servingName: r.servingName,
    custom: true,
  );

  Future<Food> createFood({
    required String name,
    required Macros per100g,
    double? servingGrams,
    String? servingName,
  }) async {
    final id = _uuid.v4();
    await _db
        .into(_db.customFoods)
        .insert(
          CustomFoodsCompanion.insert(
            id: id,
            name: name.trim(),
            kcal: per100g.kcal,
            protein: per100g.protein,
            carbs: per100g.carbs,
            fat: per100g.fat,
            servingGrams: Value(servingGrams),
            servingName: Value(servingName),
            createdAt: _now(),
          ),
        );
    return Food(
      ref: 'c:$id',
      name: name.trim(),
      per100g: per100g,
      servingGrams: servingGrams,
      servingName: servingName,
      custom: true,
    );
  }

  Future<void> deleteFood(String ref) async {
    if (!ref.startsWith('c:')) return;
    await (_db.delete(_db.customFoods)
          ..where((f) => f.id.equals(ref.substring(2))))
        .go();
  }

  // ---------------------------------------------------------------------
  // Log
  // ---------------------------------------------------------------------

  Stream<List<FoodEntry>> watchDay(DateTime day) {
    final d = dayOf(day);
    final q = _db.select(_db.foodEntries)
      ..where((e) => e.day.equals(d))
      ..orderBy([(e) => OrderingTerm.asc(e.loggedAt)]);
    return q.watch().map((rows) => rows.map(_entry).toList());
  }

  /// Daily totals for the last [days] days ending with [until], oldest
  /// first; days with nothing logged are absent.
  Stream<Map<DateTime, Macros>> watchDailyTotals({
    required DateTime until,
    int days = 30,
  }) {
    final end = dayOf(until);
    final start = end.subtract(Duration(days: days - 1));
    final q = _db.select(_db.foodEntries)
      ..where((e) => e.day.isBiggerOrEqualValue(start) & e.day.isSmallerOrEqualValue(end));
    return q.watch().map((rows) {
      final totals = <DateTime, Macros>{};
      for (final r in rows) {
        final e = _entry(r);
        totals[e.day] = (totals[e.day] ?? Macros.zero) + e.macros;
      }
      return totals;
    });
  }

  /// Foods you logged recently, most recent first, without repeats —
  /// the list you pick from most of the time.
  Future<List<FoodEntry>> recent({int limit = 12}) async {
    final rows = await (_db.select(_db.foodEntries)
          ..orderBy([(e) => OrderingTerm.desc(e.loggedAt)])
          ..limit(200))
        .get();
    final seen = <String>{};
    final out = <FoodEntry>[];
    for (final r in rows) {
      final key = r.foodRef ?? 'n:${r.name.toLowerCase()}';
      if (seen.add(key)) out.add(_entry(r));
      if (out.length >= limit) break;
    }
    return out;
  }

  FoodEntry _entry(FoodEntryRow r) => FoodEntry(
    id: r.id,
    day: r.day,
    loggedAt: r.loggedAt,
    name: r.name,
    foodRef: r.foodRef,
    grams: r.grams,
    macros: Macros(kcal: r.kcal, protein: r.protein, carbs: r.carbs, fat: r.fat),
    estimate: r.estimate,
    meal: r.meal,
  );

  Future<void> log({
    required DateTime day,
    required String name,
    required String? foodRef,
    required double grams,
    required Macros per100g,
    bool estimate = false,
    String? meal,
  }) {
    final m = per100g.forGrams(grams);
    final now = _now();
    final d = dayOf(day);
    // Logging for an earlier day keeps that day's order sensible.
    final loggedAt = d == dayOf(now) ? now : d.add(const Duration(hours: 12));
    return _db
        .into(_db.foodEntries)
        .insert(
          FoodEntriesCompanion.insert(
            id: _uuid.v4(),
            day: d,
            loggedAt: loggedAt,
            name: name,
            foodRef: Value(foodRef),
            grams: grams,
            kcal: m.kcal,
            protein: m.protein,
            carbs: m.carbs,
            fat: m.fat,
            estimate: Value(estimate),
            meal: Value(meal),
          ),
        );
  }

  Future<void> logFood(Food food, double grams, DateTime day) => log(
    day: day,
    name: food.name,
    foodRef: food.ref,
    grams: grams,
    per100g: food.per100g,
    estimate: food.estimate,
  );

  Future<void> updateGrams(FoodEntry e, double grams) {
    final m = e.per100g.forGrams(grams);
    return (_db.update(_db.foodEntries)..where((x) => x.id.equals(e.id))).write(
      FoodEntriesCompanion(
        grams: Value(grams),
        kcal: Value(m.kcal),
        protein: Value(m.protein),
        carbs: Value(m.carbs),
        fat: Value(m.fat),
      ),
    );
  }

  Future<void> deleteEntry(String id) =>
      (_db.delete(_db.foodEntries)..where((e) => e.id.equals(id))).go();

  /// Puts these entries together under one meal card, e.g. "Breakfast".
  Future<void> groupAsMeal(Iterable<String> entryIds, String name) =>
      (_db.update(_db.foodEntries)..where((e) => e.id.isIn(entryIds.toList())))
          .write(FoodEntriesCompanion(meal: Value(name.trim())));

  /// Splits a meal card on [day] back into single entries.
  Future<void> ungroupMeal(DateTime day, String name) =>
      (_db.update(_db.foodEntries)
            ..where((e) => e.day.equals(dayOf(day)) & e.meal.equals(name)))
          .write(const FoodEntriesCompanion(meal: Value(null)));

  // ---------------------------------------------------------------------
  // Saved meals
  // ---------------------------------------------------------------------

  Stream<List<SavedMeal>> watchMeals() {
    final q = _db.select(_db.savedMeals).join([
      leftOuterJoin(
        _db.savedMealItems,
        _db.savedMealItems.mealId.equalsExp(_db.savedMeals.id),
      ),
    ])..orderBy([
        OrderingTerm.asc(_db.savedMeals.name),
        OrderingTerm.asc(_db.savedMealItems.position),
      ]);
    return q.watch().map((rows) {
      final meals = <String, SavedMealRow>{};
      final items = <String, List<SavedMealItem>>{};
      for (final row in rows) {
        final m = row.readTable(_db.savedMeals);
        meals[m.id] = m;
        items.putIfAbsent(m.id, () => []);
        final i = row.readTableOrNull(_db.savedMealItems);
        if (i != null) {
          items[m.id]!.add(
            SavedMealItem(
              name: i.name,
              foodRef: i.foodRef,
              grams: i.grams,
              per100g: Macros(kcal: i.kcal, protein: i.protein, carbs: i.carbs, fat: i.fat),
              estimate: i.estimate,
            ),
          );
        }
      }
      return [
        for (final m in meals.values)
          SavedMeal(id: m.id, name: m.name, items: items[m.id]!),
      ];
    });
  }

  /// Saves [items] as a meal (replacing [id] when editing one).
  /// Saving under a name that already exists replaces that meal, so
  /// "Breakfast" never shows up twice.
  Future<void> saveMeal(String name, List<SavedMealItem> items, {String? id}) =>
      _db.transaction(() async {
        final sameName = await (_db.select(_db.savedMeals)
              ..where((m) => m.name.lower().equals(name.trim().toLowerCase())))
            .get();
        await (_db.delete(_db.savedMeals)
              ..where((m) => m.id.isIn([?id, ...sameName.map((m) => m.id)])))
            .go();
        final mealId = id ?? _uuid.v4();
        await _db
            .into(_db.savedMeals)
            .insert(
              SavedMealsCompanion.insert(
                id: mealId,
                name: name.trim(),
                createdAt: _now(),
              ),
            );
        for (final (i, item) in items.indexed) {
          await _db
              .into(_db.savedMealItems)
              .insert(
                SavedMealItemsCompanion.insert(
                  id: _uuid.v4(),
                  mealId: mealId,
                  position: i,
                  foodRef: Value(item.foodRef),
                  name: item.name,
                  grams: item.grams,
                  kcal: item.per100g.kcal,
                  protein: item.per100g.protein,
                  carbs: item.per100g.carbs,
                  fat: item.per100g.fat,
                  estimate: Value(item.estimate),
                ),
              );
        }
      });

  Future<void> deleteMeal(String id) =>
      (_db.delete(_db.savedMeals)..where((m) => m.id.equals(id))).go();

  /// Logs every item of a saved meal on [day], as one meal card.
  Future<void> logMeal(SavedMeal meal, DateTime day) =>
      _db.transaction(() async {
        for (final i in meal.items) {
          await log(
            day: day,
            name: i.name,
            foodRef: i.foodRef,
            grams: i.grams,
            per100g: i.per100g,
            estimate: i.estimate,
            meal: meal.name,
          );
        }
      });
}
