import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/database/app_database.dart';

/// Whole-database export and import as one JSON document.
///
/// The phone is the only copy of the data, so a backup you can save to
/// Drive or send to yourself is what makes "local-first" safe.
class BackupService {
  BackupService(AppDatabase db) : _db = db;

  final AppDatabase _db;

  static const format = 'overload-backup';
  static const version = 1;

  Future<String> export() async {
    final doc = {
      'format': format,
      'version': version,
      'exportedAt': DateTime.now().toIso8601String(),
      'exercises': (await _db.select(_db.exercises).get())
          .map((r) => r.toJson())
          .toList(),
      'programDays': (await _db.select(_db.programDays).get())
          .map((r) => r.toJson())
          .toList(),
      'dayExercises': (await _db.select(_db.dayExercises).get())
          .map((r) => r.toJson())
          .toList(),
      'sessions': (await _db.select(_db.sessions).get())
          .map((r) => r.toJson())
          .toList(),
      'sessionSets': (await _db.select(_db.sessionSets).get())
          .map((r) => r.toJson())
          .toList(),
      'bodyweight': (await _db.select(_db.bodyweightEntries).get())
          .map((r) => r.toJson())
          .toList(),
      'customFoods': (await _db.select(_db.customFoods).get())
          .map((r) => r.toJson())
          .toList(),
      'foodEntries': (await _db.select(_db.foodEntries).get())
          .map((r) => r.toJson())
          .toList(),
      'savedMeals': (await _db.select(_db.savedMeals).get())
          .map((r) => r.toJson())
          .toList(),
      'savedMealItems': (await _db.select(_db.savedMealItems).get())
          .map((r) => r.toJson())
          .toList(),
    };
    return const JsonEncoder.withIndent(' ').convert(doc);
  }

  /// Replaces everything on the phone with the backup. Throws
  /// [FormatException] for a file that isn't an Overload backup, before
  /// anything is deleted.
  Future<void> import(String json) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw const FormatException('That file is not an Overload backup.');
    }
    if (decoded is! Map<String, dynamic> || decoded['format'] != format) {
      throw const FormatException('That file is not an Overload backup.');
    }
    List<Map<String, dynamic>> list(String key) =>
        (decoded as Map<String, dynamic>)[key] is List
        ? (decoded[key] as List).cast<Map<String, dynamic>>()
        : const [];

    // Parse everything first, so a broken file fails before the wipe.
    final exercises = list('exercises').map(ExerciseRow.fromJson).toList();
    final days = list('programDays').map(ProgramDayRow.fromJson).toList();
    final dayExercises = list(
      'dayExercises',
    ).map(DayExerciseRow.fromJson).toList();
    final sessions = list('sessions').map(SessionRow.fromJson).toList();
    final sets = list('sessionSets').map(SetRow.fromJson).toList();
    final body = list('bodyweight').map(BodyweightRow.fromJson).toList();
    // Absent in backups made before the food log existed.
    final foods = list('customFoods').map(CustomFoodRow.fromJson).toList();
    final entries = list('foodEntries').map(FoodEntryRow.fromJson).toList();
    final meals = list('savedMeals').map(SavedMealRow.fromJson).toList();
    final mealItems = list(
      'savedMealItems',
    ).map(SavedMealItemRow.fromJson).toList();

    await _db.transaction(() async {
      await wipe();
      await _db.batch((b) {
        b.insertAll(_db.exercises, exercises);
        b.insertAll(_db.programDays, days);
        b.insertAll(_db.dayExercises, dayExercises);
        b.insertAll(_db.sessions, sessions);
        b.insertAll(_db.sessionSets, sets);
        b.insertAll(_db.bodyweightEntries, body);
        b.insertAll(_db.customFoods, foods);
        b.insertAll(_db.foodEntries, entries);
        b.insertAll(_db.savedMeals, meals);
        b.insertAll(_db.savedMealItems, mealItems);
      });
    });
  }

  Future<void> wipe() => _db.transaction(() async {
    await _db.delete(_db.savedMealItems).go();
    await _db.delete(_db.savedMeals).go();
    await _db.delete(_db.foodEntries).go();
    await _db.delete(_db.customFoods).go();
    await _db.delete(_db.sessionSets).go();
    await _db.delete(_db.sessions).go();
    await _db.delete(_db.dayExercises).go();
    await _db.delete(_db.programDays).go();
    await _db.delete(_db.exercises).go();
    await _db.delete(_db.bodyweightEntries).go();
  });

  Future<bool> isEmpty() async {
    final c = countAll();
    final row = await (_db.selectOnly(_db.programDays)..addColumns([c]))
        .getSingle();
    final sessions = await (_db.selectOnly(_db.sessions)..addColumns([c]))
        .getSingle();
    return (row.read(c) ?? 0) == 0 && (sessions.read(c) ?? 0) == 0;
  }
}
