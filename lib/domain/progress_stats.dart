import 'package:collection/collection.dart';

import 'models.dart';
import 'progression.dart';

/// How one exercise has moved over a window of time.
class ExerciseTrend {
  const ExerciseTrend({
    required this.exercise,
    required this.performances,
    required this.change,
    this.stall,
  });

  final Stall? stall;
  final Exercise exercise;

  /// Every performance, oldest first.
  final List<PastPerformance> performances;

  /// Change in best-set score across the window, or null with fewer than
  /// two sessions in it.
  final double? change;

  PastPerformance get latest => performances.last;
  bool get isBodyweight => performances.every((p) => p.topWeight <= 0);
}

/// The numbers behind the Progress tab. Pure: give it the data and a
/// "now", get the same answer every time.
abstract final class ProgressStats {
  static const window = Duration(days: 56); // 8 weeks

  /// Change from the first to the best of the last two sessions inside the
  /// window. Taking the better of the last two keeps one bad day from
  /// flipping a real upward trend negative.
  static double? changeInWindow(List<PastPerformance> perf, DateTime now) {
    final from = now.subtract(window);
    final inside = perf.where((p) => !p.date.isBefore(from)).toList();
    if (inside.length < 2) return null;
    final first = inside.first.bestScore;
    final recent = inside.reversed.take(2).map((p) => p.bestScore).max;
    return Progression.change(first, recent);
  }

  static List<ExerciseTrend> trends(
    Map<String, List<PastPerformance>> byExercise,
    Map<String, Exercise> exercises,
    DateTime now, {
    Map<String, int> repMins = const {},
    double increment = 2.5,
  }) {
    final list = [
      for (final e in byExercise.entries)
        if (e.value.isNotEmpty && exercises[e.key] != null)
          ExerciseTrend(
            exercise: exercises[e.key]!,
            performances: e.value,
            change: changeInWindow(e.value, now),
            stall: Progression.detectStall(
              e.value.map((p) => p.sets).toList(),
              repMin: repMins[e.key] ?? 8,
              increment: increment,
            ),
          ),
    ];
    // Most recently trained first: that's what you want to look up.
    list.sort((a, b) => b.latest.date.compareTo(a.latest.date));
    return list;
  }

  /// The average change across every exercise that has a trend. Null when
  /// no exercise has two sessions in the window yet.
  static double? overallChange(List<ExerciseTrend> trends) {
    final changes = trends.map((t) => t.change).whereType<double>().toList();
    if (changes.isEmpty) return null;
    return changes.average;
  }

  /// Tonnage per calendar week (Monday start), oldest first, [weeks] long,
  /// ending with the current week.
  static List<({DateTime week, double volume})> weeklyVolume(
    List<SessionSummary> sessions,
    DateTime now, {
    int weeks = 8,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    return List.generate(weeks, (i) {
      final start = thisMonday.subtract(Duration(days: 7 * (weeks - 1 - i)));
      final end = start.add(const Duration(days: 7));
      final volume = sessions
          .where((s) => !s.startedAt.isBefore(start) && s.startedAt.isBefore(end))
          .fold<double>(0, (v, s) => v + s.volume);
      return (week: start, volume: volume);
    });
  }

  static int sessionsInWindow(List<SessionSummary> sessions, DateTime now) =>
      sessions.where((s) => !s.startedAt.isBefore(now.subtract(window))).length;

  /// Bodyweight change over the last [days], comparing the average of the
  /// first and last three weigh-ins so daily water swings cancel out.
  static double? bodyweightChange(
    List<BodyweightEntry> entries,
    DateTime now, {
    int days = 30,
  }) {
    final inside = entries
        .where((e) => !e.date.isBefore(now.subtract(Duration(days: days))))
        .toList();
    if (inside.length < 2) return null;
    final n = inside.length >= 6 ? 3 : 1;
    final first = inside.take(n).map((e) => e.weight).average;
    final last = inside.reversed.take(n).map((e) => e.weight).average;
    return last - first;
  }
}
