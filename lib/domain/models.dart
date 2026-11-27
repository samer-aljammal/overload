import 'package:equatable/equatable.dart';

import 'progression.dart';

class Exercise extends Equatable {
  const Exercise({required this.id, required this.name});

  final String id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}

class DayExercise extends Equatable {
  const DayExercise({
    required this.id,
    required this.exercise,
    required this.sets,
    required this.repMin,
    required this.repMax,
  });

  final String id;
  final Exercise exercise;
  final int sets;
  final int repMin;
  final int repMax;

  String get rangeLabel => repMin == repMax ? '$repMin' : '$repMin–$repMax';

  @override
  List<Object?> get props => [id, exercise, sets, repMin, repMax];
}

class ProgramDay extends Equatable {
  const ProgramDay({
    required this.id,
    required this.name,
    required this.position,
    required this.exercises,
  });

  final String id;
  final String name;
  final int position;
  final List<DayExercise> exercises;

  @override
  List<Object?> get props => [id, name, position, exercises];
}

/// A set row as the session screen sees it.
class SessionSet extends Equatable {
  const SessionSet({
    required this.id,
    required this.exerciseId,
    required this.exerciseOrder,
    required this.setIndex,
    required this.weight,
    required this.reps,
    required this.done,
  });

  final String id;
  final String exerciseId;
  final int exerciseOrder;
  final int setIndex;
  final double weight;
  final int reps;
  final bool done;

  SetRecord get record => SetRecord(weight, reps);

  /// A planned set with nothing to go on yet (first time doing the lift).
  bool get isBlank => !done && weight == 0 && reps == 0;

  @override
  List<Object?> get props => [
    id,
    exerciseId,
    exerciseOrder,
    setIndex,
    weight,
    reps,
    done,
  ];
}

/// The sets of one exercise performed in one finished session.
class PastPerformance extends Equatable {
  const PastPerformance({
    required this.sessionId,
    required this.date,
    required this.sets,
  });

  final String sessionId;
  final DateTime date;
  final List<SetRecord> sets;

  SetRecord? get best => Progression.bestSet(sets);
  double get bestScore => best == null ? 0 : Progression.score(best!);
  double get volume => Progression.volume(sets);
  double get topWeight =>
      sets.fold(0, (m, s) => s.weight > m ? s.weight : m);

  @override
  List<Object?> get props => [sessionId, date, sets];
}

/// A finished session, for history lists.
class SessionSummary extends Equatable {
  const SessionSummary({
    required this.id,
    required this.dayId,
    required this.title,
    required this.startedAt,
    required this.finishedAt,
    required this.exerciseCount,
    required this.setCount,
    required this.volume,
  });

  final String id;
  final String? dayId;
  final String title;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final int exerciseCount;
  final int setCount;
  final double volume;

  Duration? get duration => finishedAt?.difference(startedAt);

  @override
  List<Object?> get props => [id, title, startedAt, finishedAt, setCount];
}

class BodyweightEntry extends Equatable {
  const BodyweightEntry({
    required this.id,
    required this.date,
    required this.weight,
  });

  final String id;
  final DateTime date;
  final double weight;

  @override
  List<Object?> get props => [id, date, weight];
}
