import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../domain/models.dart';
import '../domain/progression.dart';

/// Program, exercises and sessions. The only class that writes SQL for
/// training data; screens talk to it, never to [AppDatabase] directly.
class TrainingRepository {
  TrainingRepository(AppDatabase db, {DateTime Function()? clock})
    : _db = db,
      _now = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;
  static const _uuid = Uuid();

  String _id() => _uuid.v4();

  // ---------------------------------------------------------------------
  // Exercises
  // ---------------------------------------------------------------------

  Stream<List<Exercise>> watchExercises() {
    final q = _db.select(_db.exercises)
      ..orderBy([(e) => OrderingTerm.asc(e.name.collate(Collate.noCase))]);
    return q.watch().map((rows) => rows.map(_exercise).toList());
  }

  /// Returns the existing exercise when one with the same name (ignoring
  /// case and spacing) exists, so "Bench press" and "bench press " are
  /// one history, not two.
  Future<Exercise> findOrCreateExercise(String name) async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final all = await _db.select(_db.exercises).get();
    final existing = all.firstWhereOrNull(
      (e) => e.name.toLowerCase() == clean.toLowerCase(),
    );
    if (existing != null) return _exercise(existing);
    final row = ExercisesCompanion.insert(
      id: _id(),
      name: clean,
      createdAt: _now(),
    );
    await _db.into(_db.exercises).insert(row);
    return Exercise(id: row.id.value, name: clean);
  }

  Future<Map<String, Exercise>> exercisesById() async {
    final rows = await _db.select(_db.exercises).get();
    return {for (final r in rows) r.id: _exercise(r)};
  }

  Future<void> renameExercise(String id, String name) =>
      (_db.update(_db.exercises)..where((e) => e.id.equals(id))).write(
        ExercisesCompanion(name: Value(name.trim())),
      );

  Exercise _exercise(ExerciseRow r) => Exercise(id: r.id, name: r.name);

  // ---------------------------------------------------------------------
  // Program
  // ---------------------------------------------------------------------

  Stream<List<ProgramDay>> watchDays() {
    final q = _db.select(_db.programDays).join([
      leftOuterJoin(
        _db.dayExercises,
        _db.dayExercises.dayId.equalsExp(_db.programDays.id),
      ),
      leftOuterJoin(
        _db.exercises,
        _db.exercises.id.equalsExp(_db.dayExercises.exerciseId),
      ),
    ])..orderBy([
        OrderingTerm.asc(_db.programDays.position),
        OrderingTerm.asc(_db.dayExercises.position),
      ]);

    return q.watch().map((rows) {
      final days = <String, ProgramDayRow>{};
      final exercises = <String, List<DayExercise>>{};
      for (final row in rows) {
        final day = row.readTable(_db.programDays);
        days[day.id] = day;
        exercises.putIfAbsent(day.id, () => []);
        final de = row.readTableOrNull(_db.dayExercises);
        final ex = row.readTableOrNull(_db.exercises);
        if (de != null && ex != null) {
          exercises[day.id]!.add(
            DayExercise(
              id: de.id,
              exercise: _exercise(ex),
              sets: de.sets,
              repMin: de.repMin,
              repMax: de.repMax,
            ),
          );
        }
      }
      return days.values
          .map(
            (d) => ProgramDay(
              id: d.id,
              name: d.name,
              position: d.position,
              exercises: exercises[d.id]!,
            ),
          )
          .toList();
    });
  }

  Future<String> addDay(String name) async {
    final count = await _count(_db.programDays);
    final id = _id();
    await _db
        .into(_db.programDays)
        .insert(
          ProgramDaysCompanion.insert(
            id: id,
            name: name.trim(),
            position: count,
          ),
        );
    return id;
  }

  Future<void> renameDay(String id, String name) =>
      (_db.update(_db.programDays)..where((d) => d.id.equals(id))).write(
        ProgramDaysCompanion(name: Value(name.trim())),
      );

  Future<void> deleteDay(String id) => _db.transaction(() async {
    await (_db.delete(_db.programDays)..where((d) => d.id.equals(id))).go();
    final rest = await (_db.select(
      _db.programDays,
    )..orderBy([(d) => OrderingTerm.asc(d.position)])).get();
    await reorderDays(rest.map((d) => d.id).toList());
  });

  Future<void> reorderDays(List<String> orderedIds) => _db.transaction(() async {
    for (final (i, id) in orderedIds.indexed) {
      await (_db.update(_db.programDays)..where((d) => d.id.equals(id))).write(
        ProgramDaysCompanion(position: Value(i)),
      );
    }
  });

  Future<void> addExerciseToDay({
    required String dayId,
    required String exerciseId,
    int sets = 3,
    int repMin = 6,
    int repMax = 10,
  }) async {
    final existing = await (_db.select(
      _db.dayExercises,
    )..where((d) => d.dayId.equals(dayId))).get();
    await _db
        .into(_db.dayExercises)
        .insert(
          DayExercisesCompanion.insert(
            id: _id(),
            dayId: dayId,
            exerciseId: exerciseId,
            position: existing.length,
            sets: Value(sets),
            repMin: Value(repMin),
            repMax: Value(repMax),
          ),
        );
  }

  Future<void> updateDayExercise(
    String id, {
    required int sets,
    required int repMin,
    required int repMax,
  }) => (_db.update(_db.dayExercises)..where((d) => d.id.equals(id))).write(
    DayExercisesCompanion(
      sets: Value(sets),
      repMin: Value(repMin),
      repMax: Value(repMax),
    ),
  );

  Future<void> removeDayExercise(String id) =>
      (_db.delete(_db.dayExercises)..where((d) => d.id.equals(id))).go();

  Future<void> reorderDayExercises(List<String> orderedIds) =>
      _db.transaction(() async {
        for (final (i, id) in orderedIds.indexed) {
          await (_db.update(_db.dayExercises)..where((d) => d.id.equals(id)))
              .write(DayExercisesCompanion(position: Value(i)));
        }
      });

  /// The day that comes after the most recently trained one. The split
  /// is a loop, so after the last day comes the first.
  String? nextDayId(List<ProgramDay> days, SessionRow? lastSession) {
    if (days.isEmpty) return null;
    final lastIndex = days.indexWhere((d) => d.id == lastSession?.dayId);
    if (lastIndex < 0) return days.first.id;
    return days[(lastIndex + 1) % days.length].id;
  }

  /// The most recent finished session that belongs to a program day.
  Stream<SessionRow?> watchLastProgramSession() {
    final q = _db.select(_db.sessions)
      ..where((s) => s.finishedAt.isNotNull() & s.dayId.isNotNull())
      ..orderBy([(s) => OrderingTerm.desc(s.startedAt)])
      ..limit(1);
    return q.watchSingleOrNull();
  }

  // ---------------------------------------------------------------------
  // Sessions
  // ---------------------------------------------------------------------

  Stream<SessionRow?> watchActiveSession() {
    final q = _db.select(_db.sessions)
      ..where((s) => s.finishedAt.isNull())
      ..orderBy([(s) => OrderingTerm.desc(s.startedAt)])
      ..limit(1);
    return q.watchSingleOrNull();
  }

  Future<SessionRow?> session(String id) => (_db.select(
    _db.sessions,
  )..where((s) => s.id.equals(id))).getSingleOrNull();

  /// Starts [day] with every set pre-filled with today's target.
  Future<String> startSession(ProgramDay day, {required double increment}) =>
      _db.transaction(() async {
        final id = _id();
        await _db
            .into(_db.sessions)
            .insert(
              SessionsCompanion.insert(
                id: id,
                dayId: Value(day.id),
                title: day.name,
                startedAt: _now(),
              ),
            );
        for (final (order, de) in day.exercises.indexed) {
          final last = await lastPerformance(de.exercise.id);
          final targets = Progression.targets(
            previous: last?.sets ?? const [],
            setCount: de.sets,
            repMin: de.repMin,
            repMax: de.repMax,
            increment: increment,
          );
          for (final (i, t) in targets.indexed) {
            await _insertSet(id, de.exercise.id, order, i, t);
          }
        }
        return id;
      });

  Future<String> startEmptySession(String title) async {
    final id = _id();
    await _db
        .into(_db.sessions)
        .insert(
          SessionsCompanion.insert(id: id, title: title, startedAt: _now()),
        );
    return id;
  }

  Future<void> _insertSet(
    String sessionId,
    String exerciseId,
    int order,
    int index,
    SetRecord? target,
  ) => _db
      .into(_db.sessionSets)
      .insert(
        SessionSetsCompanion.insert(
          id: _id(),
          sessionId: sessionId,
          exerciseId: exerciseId,
          exerciseOrder: order,
          setIndex: index,
          weight: target?.weight ?? 0,
          reps: target?.reps ?? 0,
        ),
      );

  Stream<List<SessionSet>> watchSessionSets(String sessionId) {
    final q = _db.select(_db.sessionSets)
      ..where((s) => s.sessionId.equals(sessionId))
      ..orderBy([
        (s) => OrderingTerm.asc(s.exerciseOrder),
        (s) => OrderingTerm.asc(s.setIndex),
      ]);
    return q.watch().map((rows) => rows.map(_set).toList());
  }

  SessionSet _set(SetRow r) => SessionSet(
    id: r.id,
    exerciseId: r.exerciseId,
    exerciseOrder: r.exerciseOrder,
    setIndex: r.setIndex,
    weight: r.weight,
    reps: r.reps,
    done: r.completedAt != null,
  );

  Future<void> logSet(String id, {required double weight, required int reps}) =>
      (_db.update(_db.sessionSets)..where((s) => s.id.equals(id))).write(
        SessionSetsCompanion(
          weight: Value(weight),
          reps: Value(reps),
          completedAt: Value(_now()),
        ),
      );

  /// Changes the numbers without logging (editing a planned set), or
  /// un-logs a set when [done] is false.
  Future<void> updateSet(
    String id, {
    double? weight,
    int? reps,
    bool? done,
  }) => (_db.update(_db.sessionSets)..where((s) => s.id.equals(id))).write(
    SessionSetsCompanion(
      weight: weight == null ? const Value.absent() : Value(weight),
      reps: reps == null ? const Value.absent() : Value(reps),
      completedAt: done == null
          ? const Value.absent()
          : Value(done ? _now() : null),
    ),
  );

  /// Re-plans every not-yet-logged set of an exercise (used to accept a
  /// deload suggestion). Logged sets are never touched.
  Future<void> replanExercise(
    String sessionId,
    String exerciseId, {
    required double weight,
    required int reps,
  }) => (_db.update(_db.sessionSets)..where(
        (s) =>
            s.sessionId.equals(sessionId) &
            s.exerciseId.equals(exerciseId) &
            s.completedAt.isNull(),
      ))
      .write(SessionSetsCompanion(weight: Value(weight), reps: Value(reps)));

  /// Adds one more set to an exercise, copying the last set's numbers —
  /// the extra set is almost always "one more like that".
  Future<void> addSet(String sessionId, String exerciseId) async {
    final sets =
        await (_db.select(_db.sessionSets)
              ..where(
                (s) =>
                    s.sessionId.equals(sessionId) &
                    s.exerciseId.equals(exerciseId),
              )
              ..orderBy([(s) => OrderingTerm.asc(s.setIndex)]))
            .get();
    if (sets.isEmpty) return;
    final last = sets.last;
    await _insertSet(
      sessionId,
      exerciseId,
      last.exerciseOrder,
      last.setIndex + 1,
      SetRecord(last.weight, last.reps),
    );
  }

  Future<void> removeSet(String id) => _db.transaction(() async {
    final row = await (_db.select(
      _db.sessionSets,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    if (row == null) return;
    await (_db.delete(_db.sessionSets)..where((s) => s.id.equals(id))).go();
    final rest =
        await (_db.select(_db.sessionSets)
              ..where(
                (s) =>
                    s.sessionId.equals(row.sessionId) &
                    s.exerciseId.equals(row.exerciseId),
              )
              ..orderBy([(s) => OrderingTerm.asc(s.setIndex)]))
            .get();
    for (final (i, s) in rest.indexed) {
      if (s.setIndex == i) continue;
      await (_db.update(_db.sessionSets)..where((x) => x.id.equals(s.id)))
          .write(SessionSetsCompanion(setIndex: Value(i)));
    }
  });

  /// Adds an exercise that isn't on today's plan.
  Future<void> addExerciseToSession(
    String sessionId,
    String exerciseId, {
    required double increment,
    int sets = 3,
    int repMin = 8,
    int repMax = 12,
  }) => _db.transaction(() async {
    final existing = await (_db.select(
      _db.sessionSets,
    )..where((s) => s.sessionId.equals(sessionId))).get();
    if (existing.any((s) => s.exerciseId == exerciseId)) return;
    final order = existing.isEmpty
        ? 0
        : existing.map((s) => s.exerciseOrder).max + 1;
    final last = await lastPerformance(exerciseId);
    final targets = Progression.targets(
      previous: last?.sets ?? const [],
      setCount: last == null ? sets : last.sets.length,
      repMin: repMin,
      repMax: repMax,
      increment: increment,
    );
    for (final (i, t) in targets.indexed) {
      await _insertSet(sessionId, exerciseId, order, i, t);
    }
  });

  Future<void> removeExerciseFromSession(String sessionId, String exerciseId) =>
      (_db.delete(_db.sessionSets)..where(
            (s) =>
                s.sessionId.equals(sessionId) & s.exerciseId.equals(exerciseId),
          ))
          .go();

  /// Moves an exercise one slot up (-1) or down (+1) within a session.
  Future<void> moveExerciseInSession(
    String sessionId,
    String exerciseId,
    int delta,
  ) => _db.transaction(() async {
    final sets = await (_db.select(
      _db.sessionSets,
    )..where((s) => s.sessionId.equals(sessionId))).get();
    final order = sets
        .sortedBy<num>((s) => s.exerciseOrder)
        .map((s) => s.exerciseId)
        .toSet()
        .toList();
    final from = order.indexOf(exerciseId);
    final to = from + delta;
    if (from < 0 || to < 0 || to >= order.length) return;
    order
      ..removeAt(from)
      ..insert(to, exerciseId);
    for (final (i, ex) in order.indexed) {
      await (_db.update(_db.sessionSets)..where(
            (s) => s.sessionId.equals(sessionId) & s.exerciseId.equals(ex),
          ))
          .write(SessionSetsCompanion(exerciseOrder: Value(i)));
    }
  });

  /// Rep range for an exercise in a session: the program's when the
  /// session belongs to a day that plans it, otherwise a general 8–12.
  Future<({int min, int max})> repRange(String? dayId, String exerciseId) async {
    if (dayId != null) {
      final de =
          await (_db.select(_db.dayExercises)
                ..where(
                  (d) => d.dayId.equals(dayId) & d.exerciseId.equals(exerciseId),
                )
                ..limit(1))
              .getSingleOrNull();
      if (de != null) return (min: de.repMin, max: de.repMax);
    }
    return (min: 8, max: 12);
  }

  /// Ends a session. Planned sets that were never logged are dropped. A
  /// session with nothing logged is deleted instead; returns whether it
  /// was kept.
  Future<bool> finishSession(String id) => _db.transaction(() async {
    await (_db.delete(_db.sessionSets)
          ..where((s) => s.sessionId.equals(id) & s.completedAt.isNull()))
        .go();
    final remaining = await _countWhere(
      _db.sessionSets,
      _db.sessionSets.sessionId.equals(id),
    );
    if (remaining == 0) {
      await deleteSession(id);
      return false;
    }
    await (_db.update(_db.sessions)..where((s) => s.id.equals(id))).write(
      SessionsCompanion(finishedAt: Value(_now())),
    );
    return true;
  });

  Future<void> deleteSession(String id) =>
      (_db.delete(_db.sessions)..where((s) => s.id.equals(id))).go();

  // ---------------------------------------------------------------------
  // History
  // ---------------------------------------------------------------------

  /// What was done for [exerciseId] the last time it was trained in a
  /// finished session, optionally only sessions started [before] a time.
  Future<PastPerformance?> lastPerformance(
    String exerciseId, {
    DateTime? before,
  }) async {
    final latest =
        await (_db.select(_db.sessions).join([
                innerJoin(
                  _db.sessionSets,
                  _db.sessionSets.sessionId.equalsExp(_db.sessions.id),
                ),
              ])
              ..where(
                _db.sessionSets.exerciseId.equals(exerciseId) &
                    _db.sessionSets.completedAt.isNotNull() &
                    _db.sessions.finishedAt.isNotNull() &
                    (before == null
                        ? const Constant(true)
                        : _db.sessions.startedAt.isSmallerThanValue(before)),
              )
              ..orderBy([OrderingTerm.desc(_db.sessions.startedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (latest == null) return null;
    final session = latest.readTable(_db.sessions);
    final sets =
        await (_db.select(_db.sessionSets)
              ..where(
                (s) =>
                    s.sessionId.equals(session.id) &
                    s.exerciseId.equals(exerciseId) &
                    s.completedAt.isNotNull(),
              )
              ..orderBy([(s) => OrderingTerm.asc(s.setIndex)]))
            .get();
    return PastPerformance(
      sessionId: session.id,
      date: session.startedAt,
      sets: sets.map((s) => SetRecord(s.weight, s.reps)).toList(),
    );
  }

  /// Every finished performance, grouped by exercise id, oldest first.
  Stream<Map<String, List<PastPerformance>>> watchPerformances() {
    final q = _db.select(_db.sessionSets).join([
      innerJoin(
        _db.sessions,
        _db.sessions.id.equalsExp(_db.sessionSets.sessionId),
      ),
    ])
      ..where(
        _db.sessionSets.completedAt.isNotNull() &
            _db.sessions.finishedAt.isNotNull(),
      )
      ..orderBy([
        OrderingTerm.asc(_db.sessions.startedAt),
        OrderingTerm.asc(_db.sessionSets.setIndex),
      ]);
    return q.watch().map((rows) {
      final byExercise = <String, Map<String, PastPerformance>>{};
      for (final row in rows) {
        final s = row.readTable(_db.sessionSets);
        final session = row.readTable(_db.sessions);
        final perExercise = byExercise.putIfAbsent(s.exerciseId, () => {});
        final current = perExercise[session.id];
        final record = SetRecord(s.weight, s.reps);
        perExercise[session.id] = PastPerformance(
          sessionId: session.id,
          date: session.startedAt,
          sets: [...?current?.sets, record],
        );
      }
      return byExercise.map((k, v) => MapEntry(k, v.values.toList()));
    });
  }

  Stream<List<SessionSummary>> watchHistory({int? limit}) {
    final q = _db.select(_db.sessions).join([
      leftOuterJoin(
        _db.sessionSets,
        _db.sessionSets.sessionId.equalsExp(_db.sessions.id),
      ),
    ])
      ..where(_db.sessions.finishedAt.isNotNull())
      ..orderBy([OrderingTerm.desc(_db.sessions.startedAt)]);
    return q.watch().map((rows) {
      final sessions = <String, SessionRow>{};
      final sets = <String, List<SetRow>>{};
      for (final row in rows) {
        final s = row.readTable(_db.sessions);
        sessions[s.id] = s;
        final set = row.readTableOrNull(_db.sessionSets);
        sets.putIfAbsent(s.id, () => []);
        if (set != null) sets[s.id]!.add(set);
      }
      final list = sessions.values.map((s) {
        final rows = sets[s.id]!;
        return SessionSummary(
          id: s.id,
          dayId: s.dayId,
          title: s.title,
          startedAt: s.startedAt,
          finishedAt: s.finishedAt,
          exerciseCount: rows.map((r) => r.exerciseId).toSet().length,
          setCount: rows.length,
          volume: rows.fold(0, (sum, r) => sum + r.weight * r.reps),
        );
      }).toList();
      return limit == null ? list : list.take(limit).toList();
    });
  }

  // ---------------------------------------------------------------------

  Future<int> _count(TableInfo table) async {
    final c = countAll();
    final row = await (_db.selectOnly(table)..addColumns([c])).getSingle();
    return row.read(c) ?? 0;
  }

  Future<int> _countWhere(TableInfo table, Expression<bool> where) async {
    final c = countAll();
    final row =
        await (_db.selectOnly(table)
              ..addColumns([c])
              ..where(where))
            .getSingle();
    return row.read(c) ?? 0;
  }
}
