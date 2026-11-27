import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overload/core/database/app_database.dart';
import 'package:overload/data/backup_service.dart';
import 'package:overload/data/body_repository.dart';
import 'package:overload/data/program_setup.dart';
import 'package:overload/data/templates.dart';
import 'package:overload/data/training_repository.dart';
import 'package:overload/domain/models.dart';
import 'package:overload/domain/progression.dart';

void main() {
  late AppDatabase db;
  late TrainingRepository repo;
  late DateTime clock;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    clock = DateTime(2026, 11, 2, 18);
    repo = TrainingRepository(db, clock: () => clock);
  });

  tearDown(() => db.close());

  Future<ProgramDay> pushDay() async {
    final dayId = await repo.addDay('Push');
    final bench = await repo.findOrCreateExercise('Bench press');
    await repo.addExerciseToDay(
      dayId: dayId,
      exerciseId: bench.id,
      sets: 2,
      repMin: 6,
      repMax: 8,
    );
    return (await repo.watchDays().first).single;
  }

  /// Runs a whole session: start, log every planned set with [sets], finish.
  Future<String> train(ProgramDay day, List<SetRecord> sets) async {
    final id = await repo.startSession(day, increment: 2.5);
    final planned = await repo.watchSessionSets(id).first;
    for (final (i, s) in planned.indexed) {
      await repo.logSet(s.id, weight: sets[i].weight, reps: sets[i].reps);
    }
    await repo.finishSession(id);
    clock = clock.add(const Duration(days: 2));
    return id;
  }

  test('exercise names are de-duplicated ignoring case and spaces', () async {
    final a = await repo.findOrCreateExercise('Bench press');
    final b = await repo.findOrCreateExercise('  bench   PRESS ');
    expect(b.id, a.id);
    expect(await repo.watchExercises().first, hasLength(1));
  });

  test('first session starts blank; the next is pre-filled with targets', () async {
    final day = await pushDay();
    final first = await repo.startSession(day, increment: 2.5);
    final blank = await repo.watchSessionSets(first).first;
    expect(blank.every((s) => s.isBlank), isTrue);
    for (final s in blank) {
      await repo.logSet(s.id, weight: 80, reps: 7);
    }
    await repo.finishSession(first);
    clock = clock.add(const Duration(days: 2));

    final second = await repo.startSession(day, increment: 2.5);
    final planned = await repo.watchSessionSets(second).first;
    expect(planned.map((s) => s.record), const [SetRecord(80, 8), SetRecord(80, 8)]);
    expect(planned.every((s) => !s.done), isTrue);
  });

  test('topping the range adds weight next session', () async {
    final day = await pushDay();
    await train(day, const [SetRecord(80, 8), SetRecord(80, 8)]);
    final id = await repo.startSession(day, increment: 2.5);
    final planned = await repo.watchSessionSets(id).first;
    expect(planned.map((s) => s.record), const [SetRecord(82.5, 6), SetRecord(82.5, 6)]);
  });

  test('finishing drops unlogged sets; nothing logged deletes the session', () async {
    final day = await pushDay();
    final id = await repo.startSession(day, increment: 2.5);
    final planned = await repo.watchSessionSets(id).first;
    await repo.logSet(planned.first.id, weight: 60, reps: 8);
    expect(await repo.finishSession(id), isTrue);
    expect(await repo.watchSessionSets(id).first, hasLength(1));

    final empty = await repo.startSession(day, increment: 2.5);
    expect(await repo.finishSession(empty), isFalse);
    expect(await repo.session(empty), isNull);
  });

  test('last performance skips the session in progress', () async {
    final day = await pushDay();
    await train(day, const [SetRecord(70, 8), SetRecord(70, 7)]);
    final active = await repo.startSession(day, increment: 2.5);
    final sets = await repo.watchSessionSets(active).first;
    await repo.logSet(sets.first.id, weight: 100, reps: 1);

    final bench = (await repo.watchExercises().first).single;
    final last = await repo.lastPerformance(bench.id);
    expect(last!.sets, const [SetRecord(70, 8), SetRecord(70, 7)]);
  });

  test('removing a set re-numbers the rest', () async {
    final day = await pushDay();
    final id = await repo.startSession(day, increment: 2.5);
    final bench = (await repo.watchExercises().first).single;
    await repo.addSet(id, bench.id);
    var sets = await repo.watchSessionSets(id).first;
    expect(sets.map((s) => s.setIndex), [0, 1, 2]);
    await repo.removeSet(sets[1].id);
    sets = await repo.watchSessionSets(id).first;
    expect(sets.map((s) => s.setIndex), [0, 1]);
  });

  test('ad-hoc exercises join the end of a session', () async {
    final day = await pushDay();
    final id = await repo.startSession(day, increment: 2.5);
    final curl = await repo.findOrCreateExercise('Curl');
    await repo.addExerciseToSession(id, curl.id, increment: 2.5);
    final sets = await repo.watchSessionSets(id).first;
    final curlSets = sets.where((s) => s.exerciseId == curl.id);
    expect(curlSets, hasLength(3));
    expect(curlSets.first.exerciseOrder, 1);
  });

  test('the next day follows the last trained one and wraps around', () async {
    await ProgramSetup(db, repo).applyTemplate(programTemplates.first);
    final days = await repo.watchDays().first;
    expect(repo.nextDayId(days, null), days[0].id);

    final legs = days[2];
    final id = await repo.startSession(legs, increment: 2.5);
    final s = await repo.watchSessionSets(id).first;
    await repo.logSet(s.first.id, weight: 100, reps: 5);
    await repo.finishSession(id);
    final last = await repo.watchLastProgramSession().first;
    expect(repo.nextDayId(days, last), days[0].id);
  });

  test('history totals volume per finished session', () async {
    final day = await pushDay();
    await train(day, const [SetRecord(80, 8), SetRecord(80, 6)]);
    final history = await repo.watchHistory().first;
    expect(history.single.volume, 80 * 14);
    expect(history.single.setCount, 2);
  });

  test('backup round-trips everything', () async {
    final body = BodyRepository(db);
    final day = await pushDay();
    await train(day, const [SetRecord(80, 8), SetRecord(80, 6)]);
    await body.log(DateTime(2026, 11, 1), 78.4);

    final backup = BackupService(db);
    final json = await backup.export();
    await backup.wipe();
    expect(await backup.isEmpty(), isTrue);

    await backup.import(json);
    expect((await repo.watchDays().first).single.exercises, hasLength(1));
    expect(await repo.watchHistory().first, hasLength(1));
    expect((await body.watchEntries().first).single.weight, 78.4);
  });

  test('a file that is not a backup is rejected before anything is wiped', () async {
    await pushDay();
    final backup = BackupService(db);
    await expectLater(backup.import('{"hello": 1}'), throwsFormatException);
    await expectLater(backup.import('not json'), throwsFormatException);
    expect(await repo.watchDays().first, hasLength(1));
  });

  test('one weigh-in per day', () async {
    final body = BodyRepository(db);
    await body.log(DateTime(2026, 11, 1, 7), 78.4);
    await body.log(DateTime(2026, 11, 1, 21), 79.0);
    await body.log(DateTime(2026, 11, 2, 7), 78.2);
    final entries = await body.watchEntries().first;
    expect(entries.map((e) => e.weight), [79.0, 78.2]);
  });

  test('sample data builds believable progress', () async {
    await ProgramSetup(db, repo).seedSampleData(now: DateTime(2026, 11, 27));
    final history = await repo.watchHistory().first;
    expect(history.length, greaterThan(30));
    final perf = await repo.watchPerformances().first;
    final bench = (await repo.watchExercises().first).firstWhere(
      (e) => e.name == 'Bench press',
    );
    final benchPerf = perf[bench.id]!;
    expect(benchPerf.last.bestScore, greaterThan(benchPerf.first.bestScore));
  });
}
