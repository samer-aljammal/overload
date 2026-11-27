import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../domain/program_parser.dart';
import '../domain/progression.dart';
import 'templates.dart';
import 'training_repository.dart';

/// Applies a [ProgramTemplate], and builds the sample data used to
/// explore the app (and for the README screenshots).
class ProgramSetup {
  ProgramSetup(AppDatabase db, TrainingRepository training)
    : _db = db,
      _training = training;

  final AppDatabase _db;
  final TrainingRepository _training;

  Future<void> applyTemplate(ProgramTemplate template) =>
      _db.transaction(() async {
        for (final day in template.days) {
          final dayId = await _training.addDay(day.name);
          for (final ex in day.exercises) {
            final exercise = await _training.findOrCreateExercise(ex.name);
            await _training.addExerciseToDay(
              dayId: dayId,
              exerciseId: exercise.id,
              sets: ex.sets,
              repMin: ex.repMin,
              repMax: ex.repMax,
            );
          }
        }
      });

  /// Saves a program parsed from pasted text. With [replace], the current
  /// days are removed first; past sessions stay in history either way,
  /// and exercises with the same name keep their history.
  Future<void> applyParsed(ParsedProgram program, {required bool replace}) =>
      _db.transaction(() async {
        if (replace) await _db.delete(_db.programDays).go();
        for (final day in program.days) {
          final dayId = await _training.addDay(day.name);
          for (final ex in day.exercises) {
            final exercise = await _training.findOrCreateExercise(ex.name);
            await _training.addExerciseToDay(
              dayId: dayId,
              exerciseId: exercise.id,
              sets: ex.sets,
              repMin: ex.repMin,
              repMax: ex.repMax,
            );
          }
        }
      });

  /// Ten weeks of Push / Pull / Legs, five sessions a week, progressing by
  /// double progression with the odd bad day — so the charts look like a
  /// real person's, not a straight line.
  Future<void> seedSampleData({DateTime? now}) async {
    final today = now ?? DateTime.now();
    final template = programTemplates.first;
    await applyTemplate(template);

    const startWeights = {
      'Bench press': 60.0,
      'Overhead press': 37.5,
      'Incline dumbbell press': 22.0,
      'Lateral raise': 8.0,
      'Triceps pushdown': 25.0,
      'Deadlift': 110.0,
      'Pull-up': 0.0,
      'Barbell row': 55.0,
      'Face pull': 15.0,
      'Biceps curl': 12.0,
      'Squat': 80.0,
      'Romanian deadlift': 70.0,
      'Leg press': 140.0,
      'Leg curl': 35.0,
      'Calf raise': 60.0,
    };
    const startReps = {'Pull-up': 5};

    final random = Random(11);
    final uuid = const Uuid();
    final exercises = {
      for (final e in await _db.select(_db.exercises).get()) e.name: e.id,
    };
    final days = await (_db.select(
      _db.programDays,
    )..orderBy([(d) => OrderingTerm.asc(d.position)])).get();

    // Per exercise: the sets done last time.
    final last = <String, List<SetRecord>>{};

    // Mon, Tue, Thu, Fri, Sat for 10 weeks, ending before today.
    final start = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(const Duration(days: 70));
    var dayIndex = 0;

    await _db.transaction(() async {
      for (var d = 0; d < 70; d++) {
        final date = start.add(Duration(days: d));
        if (date.weekday == DateTime.wednesday ||
            date.weekday == DateTime.sunday) {
          continue;
        }
        if (random.nextDouble() < 0.08) continue; // a missed day
        final tDay = template.days[dayIndex % template.days.length];
        final dbDay = days[dayIndex % days.length];
        dayIndex++;

        final startedAt = date.add(
          Duration(hours: 17 + random.nextInt(3), minutes: random.nextInt(50)),
        );
        final sessionId = uuid.v4();
        await _db
            .into(_db.sessions)
            .insert(
              SessionsCompanion.insert(
                id: sessionId,
                dayId: Value(dbDay.id),
                title: dbDay.name,
                startedAt: startedAt,
                finishedAt: Value(
                  startedAt.add(Duration(minutes: 55 + random.nextInt(30))),
                ),
              ),
            );

        var minute = 4;
        for (final (order, ex) in tDay.exercises.indexed) {
          final exerciseId = exercises[ex.name]!;
          final previous = last[ex.name];
          final increment = startWeights[ex.name]! < 20 ? 1.0 : 2.5;
          final plan = previous == null
              ? List.generate(
                  ex.sets,
                  (_) => SetRecord(
                    startWeights[ex.name]!,
                    startReps[ex.name] ?? ex.repMin,
                  ),
                )
              : Progression.targets(
                  previous: previous,
                  setCount: ex.sets,
                  repMin: ex.repMin,
                  repMax: ex.repMax,
                  increment: increment,
                ).cast<SetRecord>();

          final done = <SetRecord>[];
          for (final (i, target) in plan.indexed) {
            // Most days you hit the plan; sometimes a rep short, later
            // sets fade a little more often.
            final roll = random.nextDouble();
            final miss = roll < 0.08 + i * 0.04 ? 1 : 0;
            var reps = max(1, target.reps - miss);
            // Keep bodyweight work believable: real people add a belt
            // and weight long before 20-rep pull-up sets.
            if (target.weight == 0) reps = min(reps, ex.repMax + 2);
            done.add(SetRecord(target.weight, reps));
            minute += 2 + random.nextInt(2);
            await _db
                .into(_db.sessionSets)
                .insert(
                  SessionSetsCompanion.insert(
                    id: uuid.v4(),
                    sessionId: sessionId,
                    exerciseId: exerciseId,
                    exerciseOrder: order,
                    setIndex: i,
                    weight: target.weight,
                    reps: reps,
                    completedAt: Value(
                      startedAt.add(Duration(minutes: minute)),
                    ),
                  ),
                );
          }
          last[ex.name] = done;
        }
      }

      // Weigh-ins: about twice a week, a slow lean bulk with daily noise.
      for (var d = 0; d <= 70; d += 3 + random.nextInt(2)) {
        final date = start.add(Duration(days: d, hours: 8));
        final weight = 76.0 + d * 0.022 + (random.nextDouble() - 0.5) * 0.8;
        await _db
            .into(_db.bodyweightEntries)
            .insert(
              BodyweightEntriesCompanion.insert(
                id: uuid.v4(),
                date: date,
                weight: double.parse(weight.toStringAsFixed(1)),
              ),
            );
      }
    });
  }
}
