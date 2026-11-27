import 'package:flutter_test/flutter_test.dart';
import 'package:overload/domain/models.dart';
import 'package:overload/domain/progress_stats.dart';
import 'package:overload/domain/progression.dart';

PastPerformance perf(DateTime date, double weight, int reps) => PastPerformance(
  sessionId: date.toIso8601String(),
  date: date,
  sets: [SetRecord(weight, reps)],
);

SessionSummary session(DateTime date, double volume) => SessionSummary(
  id: date.toIso8601String(),
  dayId: null,
  title: 'Push',
  startedAt: date,
  finishedAt: date.add(const Duration(hours: 1)),
  exerciseCount: 1,
  setCount: 3,
  volume: volume,
);

void main() {
  final now = DateTime(2026, 11, 27, 12);

  group('changeInWindow', () {
    test('needs two sessions inside the window', () {
      expect(
        ProgressStats.changeInWindow([perf(now, 100, 1)], now),
        isNull,
      );
    });

    test('ignores sessions older than eight weeks', () {
      final p = [
        perf(now.subtract(const Duration(days: 90)), 50, 1),
        perf(now.subtract(const Duration(days: 30)), 100, 1),
        perf(now, 110, 1),
      ];
      expect(ProgressStats.changeInWindow(p, now), closeTo(0.10, 1e-9));
    });

    test('one bad last day does not erase the trend', () {
      final p = [
        perf(now.subtract(const Duration(days: 40)), 100, 1),
        perf(now.subtract(const Duration(days: 3)), 110, 1),
        perf(now, 95, 1),
      ];
      expect(ProgressStats.changeInWindow(p, now), closeTo(0.10, 1e-9));
    });
  });

  test('overall change averages exercises with a trend', () {
    const bench = Exercise(id: 'b', name: 'Bench');
    const squat = Exercise(id: 's', name: 'Squat');
    final trends = ProgressStats.trends(
      {
        'b': [perf(now.subtract(const Duration(days: 20)), 100, 1), perf(now, 110, 1)],
        's': [perf(now.subtract(const Duration(days: 20)), 100, 1), perf(now, 120, 1)],
      },
      {'b': bench, 's': squat},
      now,
    );
    expect(ProgressStats.overallChange(trends), closeTo(0.15, 1e-9));
  });

  test('weekly volume buckets by Monday-start weeks, current week last', () {
    // 27 Nov 2026 is a Friday; this week starts Monday 23 Nov.
    final weeks = ProgressStats.weeklyVolume(
      [
        session(DateTime(2026, 11, 23, 18), 1000),
        session(DateTime(2026, 11, 26, 18), 500),
        session(DateTime(2026, 11, 22, 18), 700), // Sunday, previous week
      ],
      now,
      weeks: 3,
    );
    expect(weeks.map((w) => w.week), [
      DateTime(2026, 11, 9),
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 23),
    ]);
    expect(weeks.map((w) => w.volume), [0, 700, 1500]);
  });

  test('bodyweight change compares the ends of the last 30 days', () {
    final entries = [
      for (var i = 0; i < 10; i++)
        BodyweightEntry(
          id: '$i',
          date: now.subtract(Duration(days: 27 - i * 3)),
          weight: 80 + i * 0.2,
        ),
    ];
    // first three avg 80.2, last three avg 81.6
    expect(ProgressStats.bodyweightChange(entries, now), closeTo(1.4, 1e-9));
  });
}
