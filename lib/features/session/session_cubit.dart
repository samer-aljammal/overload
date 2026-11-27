import 'dart:async';

import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/database/app_database.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../../domain/progression.dart';

/// One exercise card on the session screen.
class SessionExercise extends Equatable {
  const SessionExercise({
    required this.exercise,
    required this.repMin,
    required this.repMax,
    required this.sets,
    required this.previous,
    this.stall,
  });

  /// Set when this lift has stopped progressing (see
  /// [Progression.detectStall]).
  final Stall? stall;

  bool get complete => sets.isNotEmpty && sets.every((s) => s.done);

  int get beatCount =>
      sets.where((s) => s.done && outcomeOf(s) == SetOutcome.beat).length;

  final Exercise exercise;
  final int repMin;
  final int repMax;
  final List<SessionSet> sets;

  /// The last finished session's sets for this exercise, if any.
  final PastPerformance? previous;

  SetRecord? previousAt(int index) {
    final p = previous?.sets;
    if (p == null || index >= p.length) return null;
    return p[index];
  }

  SetOutcome outcomeOf(SessionSet set) =>
      Progression.compare(set.record, previousAt(set.setIndex));

  String get reason => Progression.reason(
    previous: previous?.sets ?? const [],
    setCount: sets.length,
    repMax: repMax,
  );

  int get doneCount => sets.where((s) => s.done).length;

  @override
  List<Object?> get props => [exercise, repMin, repMax, sets, previous, stall];
}

class SessionState extends Equatable {
  const SessionState({
    this.session,
    this.exercises = const [],
    this.loading = true,
    this.missing = false,
  });

  final SessionRow? session;
  final List<SessionExercise> exercises;
  final bool loading;

  /// The session was deleted or finished elsewhere.
  final bool missing;

  int get totalSets => exercises.fold(0, (n, e) => n + e.sets.length);
  int get doneSets => exercises.fold(0, (n, e) => n + e.doneCount);

  int get beatSets => exercises.fold(
    0,
    (n, e) =>
        n +
        e.sets
            .where((s) => s.done && e.outcomeOf(s) == SetOutcome.beat)
            .length,
  );

  double get volume => exercises.fold(
    0,
    (v, e) => v + Progression.volume(
      e.sets.where((s) => s.done).map((s) => s.record),
    ),
  );

  SessionState copyWith({
    SessionRow? session,
    List<SessionExercise>? exercises,
    bool? loading,
    bool? missing,
  }) => SessionState(
    session: session ?? this.session,
    exercises: exercises ?? this.exercises,
    loading: loading ?? this.loading,
    missing: missing ?? this.missing,
  );

  @override
  List<Object?> get props => [session, exercises, loading, missing];
}

class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required String sessionId,
    required TrainingRepository training,
    required SettingsRepository settings,
  }) : _id = sessionId,
       _training = training,
       _settings = settings,
       super(const SessionState()) {
    unawaited(_start());
  }

  final String _id;
  final TrainingRepository _training;
  final SettingsRepository _settings;
  StreamSubscription<List<SessionExercise>>? _sub;

  // Looked up once per exercise; none of these change during a session.
  final _names = <String, Exercise>{};
  final _previous = <String, PastPerformance?>{};
  final _ranges = <String, ({int min, int max})>{};
  final _stalls = <String, Stall?>{};
  Map<String, List<PastPerformance>>? _history;

  double get increment => _settings.increment;

  Future<void> _start() async {
    final session = await _training.session(_id);
    if (session == null) {
      emit(state.copyWith(loading: false, missing: true));
      return;
    }
    emit(state.copyWith(session: session));
    // asyncMap runs one lookup at a time, so a burst of quick taps can
    // never emit an older list after a newer one.
    _sub = _training
        .watchSessionSets(_id)
        .asyncMap(_build)
        .listen((exercises) {
          if (!isClosed) {
            emit(state.copyWith(exercises: exercises, loading: false));
          }
        });
  }

  Future<List<SessionExercise>> _build(List<SessionSet> sets) async {
    final byExercise = groupBy(sets, (SessionSet s) => s.exerciseId);
    final unknown = byExercise.keys.where((id) => !_names.containsKey(id));
    if (unknown.isNotEmpty) {
      _names.addAll(await _training.exercisesById());
      for (final id in byExercise.keys) {
        if (!_previous.containsKey(id)) {
          _previous[id] = await _training.lastPerformance(
            id,
            before: state.session!.startedAt,
          );
        }
        _ranges[id] ??= await _training.repRange(state.session!.dayId, id);
        if (!_stalls.containsKey(id)) {
          _history ??= await _training.watchPerformances().first;
          final before = (_history![id] ?? const <PastPerformance>[])
              .where((p) => p.date.isBefore(state.session!.startedAt))
              .map((p) => p.sets)
              .toList();
          _stalls[id] = Progression.detectStall(
            before,
            repMin: _ranges[id]!.min,
            increment: increment,
          );
        }
      }
    }
    return byExercise.entries
            .map(
              (e) => SessionExercise(
                exercise: _names[e.key] ?? Exercise(id: e.key, name: 'Exercise'),
                repMin: _ranges[e.key]!.min,
                repMax: _ranges[e.key]!.max,
                sets: e.value,
                previous: _previous[e.key],
                stall: _stalls[e.key],
              ),
            )
            .toList()
          ..sort(
            (a, b) =>
                a.sets.first.exerciseOrder.compareTo(b.sets.first.exerciseOrder),
          );
  }

  Future<void> logSet(SessionSet set, {required double weight, required int reps}) =>
      _training.logSet(set.id, weight: weight, reps: reps);

  Future<void> savePlanned(SessionSet set, {required double weight, required int reps}) =>
      _training.updateSet(set.id, weight: weight, reps: reps);

  Future<void> unlog(SessionSet set) => _training.updateSet(set.id, done: false);

  Future<void> addSet(String exerciseId) => _training.addSet(_id, exerciseId);

  /// Accepts a stall's deload: every set not yet logged gets the lighter
  /// target.
  Future<void> applyDeload(String exerciseId, SetRecord deload) =>
      _training.replanExercise(
        _id,
        exerciseId,
        weight: deload.weight,
        reps: deload.reps,
      );

  Future<void> removeSet(SessionSet set) => _training.removeSet(set.id);

  Future<void> addExercise(String name) async {
    final exercise = await _training.findOrCreateExercise(name);
    await _training.addExerciseToSession(
      _id,
      exercise.id,
      increment: increment,
    );
  }

  Future<void> removeExercise(String exerciseId) =>
      _training.removeExerciseFromSession(_id, exerciseId);

  Future<void> moveExercise(String exerciseId, int delta) =>
      _training.moveExerciseInSession(_id, exerciseId, delta);

  /// Returns whether the session was kept (anything was logged).
  Future<bool> finish() async {
    await _sub?.cancel();
    return _training.finishSession(_id);
  }

  Future<void> discard() async {
    await _sub?.cancel();
    await _training.deleteSession(_id);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
