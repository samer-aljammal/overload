import 'package:equatable/equatable.dart';

class ParsedExercise extends Equatable {
  const ParsedExercise(this.name, this.sets, this.repMin, this.repMax);

  final String name;
  final int sets;
  final int repMin;
  final int repMax;

  @override
  List<Object?> get props => [name, sets, repMin, repMax];

  @override
  String toString() => '$name $sets×$repMin–$repMax';
}

class ParsedDay extends Equatable {
  const ParsedDay(this.name, this.exercises);

  final String name;
  final List<ParsedExercise> exercises;

  @override
  List<Object?> get props => [name, exercises];
}

class ParsedProgram {
  const ParsedProgram({required this.days, required this.restDays});

  /// Training days in order. Rest days are left out: the split loops
  /// over training days, and the app always suggests the day after the
  /// last one you trained, whenever that was.
  final List<ParsedDay> days;
  final int restDays;

  int get exerciseCount => days.fold(0, (n, d) => n + d.exercises.length);
  bool get isEmpty => exerciseCount == 0;
}

/// Turns a program written as plain text — the way people keep it in a
/// notes app — into days and exercises.
///
/// It understands:
/// - day headers: `DAY 1 — PUSH`, `Day 2: Pull`, `Push day`, `LEGS:`
/// - exercises: `1. Barbell Bench Press — 4×4–6`, `- Squat 3x5`,
///   `Leg press: 3 x 10-12 reps`, `Curl 3×12`
///
/// Everything else — section titles ("Chest"), notes, superset hints — is
/// ignored, because it has no sets × reps in it. No network, no AI: the
/// same text always gives the same program.
abstract final class ProgramParser {
  // `Barbell Bench Press — 4×4–6`, with optional numbering or bullet.
  // Sets and reps may be joined by ×/x, by "sets (of)", or by just a
  // space: `Bench press 3 5–8`, `Curl 3 sets of 10-12`.
  static final _exercise = RegExp(
    r'^\s*(?:\d{1,2}\s*[.)]\s*|[-•*·]\s*)?' // "1." / "2)" / "-" / "•"
    r'(.+?)' // name
    r'[\s:—–\-,|]*' // separator
    r'(\d{1,2})' // sets
    r'(?:\s*(?:[x×X*]|sets?(?:\s*(?:of|x|×))?)\s*|\s+)' // × / "sets of" / space
    r'(\d{1,3})' // reps (or bottom of range)
    r'(?:\s*(?:[-–—~]|to)\s*(\d{1,3}))?' // top of range
    r'\s*(?:reps?|r)?\.?\s*$',
    caseSensitive: false,
  );

  // `DAY 1 — PUSH`, `Day 3: Legs`, `day 4 - rest`
  static final _numberedDay = RegExp(
    r'^\s*day\s*\d{1,2}\s*(?:[—–\-:.|]\s*)?(.*?)\s*$',
    caseSensitive: false,
  );

  // `Push day`, `PULL:`, `Legs` alone on a line before exercises.
  static final _namedDay = RegExp(
    r'^\s*([A-Za-z][A-Za-z0-9 /&+]{1,24}?)\s*(?:day)?\s*:?\s*$',
    caseSensitive: false,
  );

  static const _restWords = {'rest', 'off', 'recovery', 'rest day'};
  static const _knownDays = {
    'push',
    'pull',
    'legs',
    'leg',
    'upper',
    'lower',
    'full body',
    'fullbody',
    'arms',
    'chest',
    'back',
    'shoulders',
  };

  static ParsedProgram parse(String text) {
    final lines = text
        .replaceAll('\r', '')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final hasNumberedDays = lines.any((l) => _numberedDay.hasMatch(l));
    final days = <ParsedDay>[];
    var rest = 0;
    String? currentName;
    var current = <ParsedExercise>[];
    var currentIsRest = false;

    void close() {
      if (currentIsRest) {
        rest++;
      } else if (current.isNotEmpty) {
        days.add(
          ParsedDay(currentName ?? 'Day ${days.length + 1}', current),
        );
      }
      current = <ParsedExercise>[];
      currentName = null;
      currentIsRest = false;
    }

    for (final line in lines) {
      final ex = _exercise.firstMatch(line);
      if (ex != null) {
        final parsed = _toExercise(ex);
        if (parsed != null && !currentIsRest) current.add(parsed);
        continue;
      }

      final numbered = _numberedDay.firstMatch(line);
      if (numbered != null) {
        close();
        final name = numbered.group(1)!.trim();
        currentIsRest = _restWords.contains(name.toLowerCase());
        currentName = name.isEmpty ? null : _titleCase(name);
        continue;
      }

      // Without "Day N" headers, a known split name on its own line
      // starts a new day ("Push", "LEGS:", "Upper day").
      if (!hasNumberedDays) {
        final named = _namedDay.firstMatch(line);
        final word = named?.group(1)?.trim().toLowerCase();
        if (word != null && (_knownDays.contains(word) || _restWords.contains(word))) {
          close();
          currentIsRest = _restWords.contains(word);
          currentName = _titleCase(named!.group(1)!.trim());
        }
      }
      // Anything else (section titles, notes) is ignored.
    }
    close();
    return ParsedProgram(days: days, restDays: rest);
  }

  static ParsedExercise? _toExercise(RegExpMatch m) {
    final name = m
        .group(1)!
        .replaceAll(RegExp(r'[\s:—–\-,|]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty || !RegExp('[A-Za-z]').hasMatch(name)) return null;
    final sets = int.parse(m.group(2)!);
    final a = int.parse(m.group(3)!);
    final b = m.group(4) == null ? a : int.parse(m.group(4)!);
    if (sets < 1 || sets > 10 || a < 1) return null;
    return ParsedExercise(
      _tidyName(name),
      sets,
      a <= b ? a : b,
      a <= b ? b : a,
    );
  }

  /// Keeps the writer's capitalisation unless the line was shouted.
  static String _tidyName(String name) =>
      name == name.toUpperCase() ? _titleCase(name) : name;

  static String _titleCase(String s) => s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
