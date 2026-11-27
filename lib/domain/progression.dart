import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// One performed (or planned) set: a load and a rep count.
///
/// A weight of 0 means a bodyweight movement (pull-ups, dips). Those are
/// compared on reps alone.
class SetRecord extends Equatable {
  const SetRecord(this.weight, this.reps);

  final double weight;
  final int reps;

  /// Weight × reps. Bodyweight sets contribute nothing — volume is a
  /// tonnage measure, and inventing a bodyweight multiplier would make the
  /// number lie.
  double get volume => weight * reps;

  @override
  List<Object?> get props => [weight, reps];

  @override
  String toString() => 'SetRecord($weight × $reps)';
}

/// An exercise that hasn't beaten its best set in a while, and the way
/// out.
class Stall extends Equatable {
  const Stall({
    required this.sessions,
    required this.record,
    required this.deload,
  });

  /// Sessions since the last new best set.
  final int sessions;

  /// The best set, the one not beaten since.
  final SetRecord record;

  /// A lighter target to rebuild from (about 10 % off, bottom of the rep
  /// range). Null for bodyweight work, where the advice is different.
  final SetRecord? deload;

  String get headline => 'No new best in $sessions sessions';

  String get advice => deload == null
      ? 'Try slower reps, or add a little weight with a belt.'
      : 'Drop to ${_w(deload!.weight)} kg for ${deload!.reps} reps and build '
            'back up. You usually pass the old best within a few weeks.';

  static String _w(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  List<Object?> get props => [sessions, record, deload];
}

/// How a set compares with the same set last session.
enum SetOutcome {
  /// More weight for at least the same reps, more reps at no less weight,
  /// or a heavier set whose estimated max is higher.
  beat,

  /// Identical weight and reps.
  matched,

  /// Everything else.
  below,

  /// There is nothing to compare with: first time, or an extra set.
  fresh,
}

/// Double progression, the rule behind the whole app.
///
/// Each exercise has a rep range, say 6–10. You keep the weight and add
/// reps until **every** set reaches the top of the range; then the weight
/// goes up by one increment and the reps reset to the bottom. It is the
/// simplest progressive-overload scheme that works for years, and it can
/// be explained on one line, so the app can show *why* it suggests a
/// number.
///
/// Everything here is pure and deterministic — no clock, no database —
/// so it is fully unit-tested.
abstract final class Progression {
  /// Estimated one-rep max (Epley). Only used to rank sets of different
  /// shapes against each other; it is never shown as a promise of what
  /// you could lift. Above 12 reps the estimate stops meaning much, so
  /// reps are capped there.
  static double estimatedMax(SetRecord set) {
    if (set.weight <= 0) return 0;
    if (set.reps <= 1) return set.weight;
    final reps = math.min(set.reps, 12);
    return set.weight * (1 + reps / 30);
  }

  /// Compares [current] with [previous], the set at the same position
  /// last session.
  static SetOutcome compare(SetRecord current, SetRecord? previous) {
    if (previous == null) return SetOutcome.fresh;
    final w = current.weight;
    final r = current.reps;
    final lw = previous.weight;
    final lr = previous.reps;
    if (w == lw && r == lr) return SetOutcome.matched;
    if ((w > lw && r >= lr) || (w >= lw && r > lr)) return SetOutcome.beat;
    // Heavier but fewer reps (or the reverse): let the estimated max decide,
    // with a small margin so rounding noise doesn't count as progress.
    if (w > 0 && lw > 0) {
      final now = estimatedMax(current);
      final then = estimatedMax(previous);
      if (now > then * 1.005) return SetOutcome.beat;
    }
    return SetOutcome.below;
  }

  /// The plan for today, given what happened last time.
  ///
  /// Returns one target per set in [setCount]. A target is null when there
  /// is no history to build on — the first session of an exercise.
  static List<SetRecord?> targets({
    required List<SetRecord> previous,
    required int setCount,
    required int repMin,
    required int repMax,
    required double increment,
  }) {
    if (previous.isEmpty) return List.filled(setCount, null);

    final working = previous.map((s) => s.weight).reduce(math.max);
    final bodyweight = working <= 0;
    final everySetTopped =
        previous.length >= setCount && previous.every((s) => s.reps >= repMax);

    if (everySetTopped && !bodyweight) {
      return List.filled(setCount, SetRecord(nextStep(working, increment), repMin));
    }

    return List.generate(setCount, (i) {
      final last = i < previous.length ? previous[i] : previous.last;
      if (bodyweight) return SetRecord(0, last.reps + 1);
      final reps = last.reps >= repMax ? last.reps : last.reps + 1;
      return SetRecord(last.weight, reps);
    });
  }

  /// One short sentence explaining [targets], for the exercise card.
  static String reason({
    required List<SetRecord> previous,
    required int setCount,
    required int repMax,
  }) {
    if (previous.isEmpty) return 'First time — find a weight you can do with good form.';
    final bodyweight = previous.every((s) => s.weight <= 0);
    final topped =
        previous.length >= setCount && previous.every((s) => s.reps >= repMax);
    if (topped && !bodyweight) return 'Every set hit $repMax last time — add weight.';
    if (bodyweight) return 'One more rep than last time.';
    return 'Goal: +1 rep. All sets at $repMax → add weight.';
  }

  /// The next loadable weight above [weight]: 80 → 82.5, and an odd
  /// 61.3 → 62.5 rather than an unloadable 63.8.
  static double nextStep(double weight, double increment) {
    if (increment <= 0) return weight;
    final steps = (weight / increment + 1e-9).floor() + 1;
    return double.parse((steps * increment).toStringAsFixed(2));
  }

  /// How many sessions without a new best set count as a stall. Three is
  /// normal noise (a bad night's sleep, a busy week); four in a row is a
  /// pattern.
  static const stallAfter = 4;

  /// Detects an exercise that has stopped progressing.
  ///
  /// [history] is every finished performance of one exercise, oldest
  /// first. It is stalled when the last [stallAfter] or more sessions
  /// produced no new best set **at the same or a heavier load** than the
  /// record. A lifter who has already dropped the weight to build back up
  /// is doing the fix, so they are not nagged about it.
  static Stall? detectStall(
    List<List<SetRecord>> history, {
    required int repMin,
    required double increment,
  }) {
    if (history.length <= stallAfter) return null;
    if (history.any((s) => s.isEmpty)) return null;

    // Progress is measured the way double progression produces it: a
    // heavier top weight, or more total reps at the same top weight.
    // (Comparing estimated maxes would miss rep gains above 12, and best
    // sets alone would miss the weaker sets catching up.)
    double top(List<SetRecord> s) => s.map((x) => x.weight).reduce(math.max);
    int repsAt(List<SetRecord> s, double w) =>
        s.where((x) => x.weight == w).fold(0, (n, x) => n + x.reps);

    var bestTop = top(history.first);
    var bestReps = repsAt(history.first, bestTop);
    var bestIndex = 0;
    for (var i = 1; i < history.length; i++) {
      final t = top(history[i]);
      final r = repsAt(history[i], t);
      if (t > bestTop || (t == bestTop && r > bestReps)) {
        bestTop = t;
        bestReps = r;
        bestIndex = i;
      }
    }
    final since = history.length - 1 - bestIndex;
    if (since < stallAfter) return null;

    final record = bestSet(history[bestIndex])!;
    final recentTop = top(history.last);
    if (recentTop < bestTop) return null; // already deloading

    if (record.weight <= 0) {
      return Stall(sessions: since, record: record, deload: null);
    }
    final deloadWeight = roundDown(recentTop * 0.9, increment);
    return Stall(
      sessions: since,
      record: record,
      deload: SetRecord(deloadWeight, repMin),
    );
  }

  static double roundDown(double value, double increment) {
    if (increment <= 0) return value;
    final steps = (value / increment + 1e-9).floor();
    return double.parse((steps * increment).toStringAsFixed(2));
  }

  /// Rounds to the nearest multiple of [increment], so 2.5 kg plates never
  /// produce a 61.3 kg target.
  static double roundToIncrement(double value, double increment) {
    if (increment <= 0) return value;
    final rounded = (value / increment).round() * increment;
    return double.parse(rounded.toStringAsFixed(2));
  }

  /// The best set of a session by estimated max (or by reps for bodyweight
  /// work). Null for an empty list.
  static SetRecord? bestSet(List<SetRecord> sets) {
    if (sets.isEmpty) return null;
    return sets.reduce((a, b) => score(b) > score(a) ? b : a);
  }

  /// A single comparable number for a set: estimated max for loaded work,
  /// reps for bodyweight work.
  static double score(SetRecord set) =>
      set.weight > 0 ? estimatedMax(set) : set.reps.toDouble();

  static double volume(Iterable<SetRecord> sets) =>
      sets.fold(0, (sum, s) => sum + s.volume);

  /// Relative change from [from] to [to], e.g. 0.08 for +8 %. Null when
  /// there is no meaningful baseline.
  static double? change(double from, double to) {
    if (from <= 0) return null;
    return to / from - 1;
  }
}
