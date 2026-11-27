import 'package:flutter_test/flutter_test.dart';
import 'package:overload/domain/progression.dart';

void main() {
  group('compare', () {
    test('no previous set is fresh', () {
      expect(Progression.compare(const SetRecord(80, 8), null), SetOutcome.fresh);
    });

    test('same numbers match', () {
      expect(
        Progression.compare(const SetRecord(80, 8), const SetRecord(80, 8)),
        SetOutcome.matched,
      );
    });

    test('one more rep at the same weight beats', () {
      expect(
        Progression.compare(const SetRecord(80, 9), const SetRecord(80, 8)),
        SetOutcome.beat,
      );
    });

    test('more weight for the same reps beats', () {
      expect(
        Progression.compare(const SetRecord(82.5, 8), const SetRecord(80, 8)),
        SetOutcome.beat,
      );
    });

    test('a rep short at the same weight is below', () {
      expect(
        Progression.compare(const SetRecord(80, 7), const SetRecord(80, 8)),
        SetOutcome.below,
      );
    });

    test('heavier with fewer reps beats only if the estimated max rises', () {
      // 85×7 ≈ 104.8 vs 80×8 ≈ 101.3
      expect(
        Progression.compare(const SetRecord(85, 7), const SetRecord(80, 8)),
        SetOutcome.beat,
      );
      // 82.5×5 ≈ 96.3 vs 80×8 ≈ 101.3
      expect(
        Progression.compare(const SetRecord(82.5, 5), const SetRecord(80, 8)),
        SetOutcome.below,
      );
    });

    test('bodyweight sets compare on reps', () {
      expect(
        Progression.compare(const SetRecord(0, 9), const SetRecord(0, 8)),
        SetOutcome.beat,
      );
      expect(
        Progression.compare(const SetRecord(0, 7), const SetRecord(0, 8)),
        SetOutcome.below,
      );
    });
  });

  group('targets (double progression)', () {
    test('first time: nothing to suggest', () {
      final t = Progression.targets(
        previous: const [],
        setCount: 3,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t, [null, null, null]);
    });

    test('below the top of the range: same weight, one more rep', () {
      final t = Progression.targets(
        previous: const [SetRecord(80, 8), SetRecord(80, 7), SetRecord(80, 6)],
        setCount: 3,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t, const [SetRecord(80, 9), SetRecord(80, 8), SetRecord(80, 7)]);
    });

    test('a set already at the top holds its reps', () {
      final t = Progression.targets(
        previous: const [SetRecord(80, 10), SetRecord(80, 9)],
        setCount: 2,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t, const [SetRecord(80, 10), SetRecord(80, 10)]);
    });

    test('every set at the top: add weight, reset to the bottom', () {
      final t = Progression.targets(
        previous: const [SetRecord(80, 10), SetRecord(80, 10), SetRecord(80, 11)],
        setCount: 3,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t, const [SetRecord(82.5, 6), SetRecord(82.5, 6), SetRecord(82.5, 6)]);
    });

    test('topping out fewer sets than planned does not add weight', () {
      final t = Progression.targets(
        previous: const [SetRecord(80, 10), SetRecord(80, 10)],
        setCount: 3,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t.every((s) => s!.weight == 80), isTrue);
      expect(t.last, const SetRecord(80, 10));
    });

    test('extra planned sets copy the last previous set', () {
      final t = Progression.targets(
        previous: const [SetRecord(60, 8)],
        setCount: 3,
        repMin: 8,
        repMax: 12,
        increment: 2.5,
      );
      expect(t, const [SetRecord(60, 9), SetRecord(60, 9), SetRecord(60, 9)]);
    });

    test('bodyweight work never gets a weight', () {
      final t = Progression.targets(
        previous: const [SetRecord(0, 10), SetRecord(0, 10)],
        setCount: 2,
        repMin: 6,
        repMax: 10,
        increment: 2.5,
      );
      expect(t, const [SetRecord(0, 11), SetRecord(0, 11)]);
    });

    test('new weight lands on the plate increment', () {
      final t = Progression.targets(
        previous: const [SetRecord(61.3, 12)],
        setCount: 1,
        repMin: 8,
        repMax: 12,
        increment: 2.5,
      );
      expect(t.single!.weight, 62.5);
    });
  });

  group('stall detection', () {
    List<List<SetRecord>> sessions(List<SetRecord> bests) =>
        [for (final b in bests) [b]];

    test('steady progress is not a stall', () {
      final h = sessions(const [
        SetRecord(80, 6),
        SetRecord(80, 7),
        SetRecord(80, 8),
        SetRecord(80, 9),
        SetRecord(80, 10),
        SetRecord(82.5, 6),
      ]);
      expect(
        Progression.detectStall(h, repMin: 6, increment: 2.5),
        isNull,
      );
    });

    test('three flat sessions are noise, four are a stall', () {
      const flat = [
        SetRecord(80, 8),
        SetRecord(80, 8),
        SetRecord(80, 7),
        SetRecord(80, 8),
      ];
      expect(
        Progression.detectStall(
          sessions(const [SetRecord(80, 7), ...flat]).sublist(0, 4),
          repMin: 6,
          increment: 2.5,
        ),
        isNull,
      );
      final stall = Progression.detectStall(
        sessions(const [SetRecord(80, 7), SetRecord(80, 8), ...flat]),
        repMin: 6,
        increment: 2.5,
      );
      expect(stall, isNotNull);
      expect(stall!.sessions, 4);
      expect(stall.record, const SetRecord(80, 8));
      // 10 % off 80 is 72, rounded down to the plate step.
      expect(stall.deload, const SetRecord(70, 6));
    });

    test('weaker sets catching up count as progress, even above 12 reps', () {
      // Best set stays 62.5×15, but the other sets keep gaining reps.
      final h = [
        const [SetRecord(62.5, 15), SetRecord(62.5, 12), SetRecord(62.5, 11)],
        const [SetRecord(62.5, 15), SetRecord(62.5, 13), SetRecord(62.5, 11)],
        const [SetRecord(62.5, 15), SetRecord(62.5, 13), SetRecord(62.5, 12)],
        const [SetRecord(62.5, 15), SetRecord(62.5, 14), SetRecord(62.5, 12)],
        const [SetRecord(62.5, 15), SetRecord(62.5, 14), SetRecord(62.5, 13)],
      ];
      expect(Progression.detectStall(h, repMin: 10, increment: 2.5), isNull);
    });

    test('an exercise already deloading is left alone', () {
      final h = sessions(const [
        SetRecord(80, 8),
        SetRecord(80, 8),
        SetRecord(80, 7),
        SetRecord(80, 8),
        SetRecord(80, 7),
        SetRecord(72.5, 6),
      ]);
      expect(Progression.detectStall(h, repMin: 6, increment: 2.5), isNull);
    });

    test('bodyweight stalls get advice but no deload weight', () {
      final h = sessions(const [
        SetRecord(0, 10),
        SetRecord(0, 10),
        SetRecord(0, 9),
        SetRecord(0, 10),
        SetRecord(0, 10),
      ]);
      final stall = Progression.detectStall(h, repMin: 6, increment: 2.5);
      expect(stall, isNotNull);
      expect(stall!.deload, isNull);
      expect(stall.advice, contains('belt'));
    });
  });

  test('estimated max uses the weight for singles and caps reps at 12', () {
    expect(Progression.estimatedMax(const SetRecord(100, 1)), 100);
    expect(Progression.estimatedMax(const SetRecord(100, 30)), 140);
    expect(Progression.estimatedMax(const SetRecord(0, 20)), 0);
  });

  test('best set and volume', () {
    const sets = [SetRecord(80, 8), SetRecord(85, 6), SetRecord(75, 10)];
    expect(Progression.bestSet(sets), const SetRecord(85, 6));
    expect(Progression.volume(sets), 640 + 510 + 750);
  });

  test('reason explains the suggestion', () {
    expect(
      Progression.reason(previous: const [], setCount: 3, repMax: 10),
      startsWith('First time'),
    );
    expect(
      Progression.reason(
        previous: const [SetRecord(80, 10), SetRecord(80, 10)],
        setCount: 2,
        repMax: 10,
      ),
      contains('add weight'),
    );
  });
}
