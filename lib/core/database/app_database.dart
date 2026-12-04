import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// The local source of truth. Overload works with no network at all: the
/// gym is the one place you can't count on signal.
///
/// Weights are stored in kilograms.
@DataClassName('ExerciseRow')
class Exercises extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One day of the split ("Push", "Day A"). Days repeat in [position] order.
@DataClassName('ProgramDayRow')
class ProgramDays extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// An exercise as planned on a day: how many sets, in which rep range.
@DataClassName('DayExerciseRow')
class DayExercises extends Table {
  TextColumn get id => text()();
  TextColumn get dayId =>
      text().references(ProgramDays, #id, onDelete: KeyAction.cascade)();
  TextColumn get exerciseId =>
      text().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get sets => integer().withDefault(const Constant(3))();
  IntColumn get repMin => integer().withDefault(const Constant(6))();
  IntColumn get repMax => integer().withDefault(const Constant(10))();

  @override
  Set<Column> get primaryKey => {id};
}

/// A visit to the gym. Unfinished while [finishedAt] is null; at most one
/// session is unfinished at a time.
@DataClassName('SessionRow')
class Sessions extends Table {
  TextColumn get id => text()();
  TextColumn get dayId => text().nullable().references(
    ProgramDays,
    #id,
    onDelete: KeyAction.setNull,
  )();

  /// The day's name when the session started, so renaming a day later
  /// doesn't rewrite history.
  TextColumn get title => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get finishedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A set inside a session. Pre-filled with the target when the session
/// starts; it counts as performed once [completedAt] is set.
@DataClassName('SetRow')
class SessionSets extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(Sessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get exerciseId =>
      text().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get exerciseOrder => integer()();
  IntColumn get setIndex => integer()();
  RealColumn get weight => real()();
  IntColumn get reps => integer()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BodyweightRow')
class BodyweightEntries extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  RealColumn get weight => real()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A food you created (values per 100 g).
@DataClassName('CustomFoodRow')
class CustomFoods extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get kcal => real()();
  RealColumn get protein => real()();
  RealColumn get carbs => real()();
  RealColumn get fat => real()();
  RealColumn get servingGrams => real().nullable()();
  TextColumn get servingName => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One logged portion. Its totals are stored, not looked up, so editing
/// or deleting a food later never rewrites what you already ate.
@DataClassName('FoodEntryRow')
class FoodEntries extends Table {
  TextColumn get id => text()();

  /// Local midnight of the day it counts towards.
  DateTimeColumn get day => dateTime()();
  DateTimeColumn get loggedAt => dateTime()();
  TextColumn get name => text()();
  TextColumn get foodRef => text().nullable()();
  RealColumn get grams => real()();
  RealColumn get kcal => real()();
  RealColumn get protein => real()();
  RealColumn get carbs => real()();
  RealColumn get fat => real()();
  BoolColumn get estimate => boolean().withDefault(const Constant(false))();

  /// The meal this was eaten as on its day (e.g. "Breakfast"); entries
  /// with the same name on a day show together as one card.
  TextColumn get meal => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SavedMealRow')
class SavedMeals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A food inside a saved meal, with its values per 100 g copied in.
@DataClassName('SavedMealItemRow')
class SavedMealItems extends Table {
  TextColumn get id => text()();
  TextColumn get mealId =>
      text().references(SavedMeals, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get foodRef => text().nullable()();
  TextColumn get name => text()();
  RealColumn get grams => real()();
  RealColumn get kcal => real()();
  RealColumn get protein => real()();
  RealColumn get carbs => real()();
  RealColumn get fat => real()();
  BoolColumn get estimate => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Exercises,
    ProgramDays,
    DayExercises,
    Sessions,
    SessionSets,
    BodyweightEntries,
    CustomFoods,
    FoodEntries,
    SavedMeals,
    SavedMealItems,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'overload',
              // Browser build (the iPhone home-screen app): SQLite compiled
              // to WebAssembly, stored in the browser's own storage. Both
              // files live in web/; see web/drift_worker.dart.
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ),
      );

  @override
  // 1: training. 2: food log. 3: meal cards (food_entries.meal).
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE INDEX idx_sets_exercise ON session_sets (exercise_id)',
      );
      await customStatement(
        'CREATE INDEX idx_sets_session ON session_sets (session_id)',
      );
      await customStatement(
        'CREATE INDEX idx_food_day ON food_entries (day)',
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(customFoods);
        await m.createTable(foodEntries);
        await m.createTable(savedMeals);
        await m.createTable(savedMealItems);
        await customStatement(
          'CREATE INDEX idx_food_day ON food_entries (day)',
        );
      }
      // From v1 the table above was created complete, with this column.
      if (from == 2) {
        await m.addColumn(foodEntries, foodEntries.meal);
      }
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
