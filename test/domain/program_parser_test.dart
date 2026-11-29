import 'package:flutter_test/flutter_test.dart';
import 'package:overload/domain/program_parser.dart';

/// A real program, pasted from a notes app as-is.
const _realProgram = '''
PPL → REST → UPPER → LOWER → REST

DAY 1 — PUSH

Strength — Chest / Shoulders / Triceps

Chest

1. Barbell Bench Press — 4×4–6
2. Smith Machine Incline Press — 3×6–8

Shoulders
3. Seated Dumbbell Shoulder Press — 3×6–10
4. Cable Lateral Raise — 3×12–20

Triceps
5. JM Press — 3×6–10
6. Overhead Cable Extension — 3×10–15

⸻

DAY 2 — PULL

Strength — Back / Biceps / Rear Delts

Back

1. Neutral-Grip Lat Pulldown — 3×6–8
2. Chest-Supported T-Bar Row — 3×6–8
3. Single-Arm Cable Row — 3×8–12

Rear Delts
4. Single-Arm Cable Rear Delt Fly — 3×12–20

Biceps / Forearms
5. EZ-Bar Curl — 3×6–10
6. Alternating Dumbbell Hammer Curl — 3×10–15
7. Reverse EZ-Bar Curl — 2×10–15

Traps
8. Cable Shrug — 2×10–15

⸻

DAY 3 — LEGS

Quads

1. Barbell Back Squat — 4×4–6
2. Leg Press — 3×8–10
3. Leg Extension — 2×12–15

Hamstrings
4. Romanian Deadlift — 3×6–8
5. Seated Leg Curl — 3×10–12

Calves
6. Standing Calf Raise — 4×8–12

Abs
7. Cable Crunch — 3×10–15

⸻

DAY 4 — REST

⸻

DAY 5 — UPPER

Hypertrophy — Arms & Shoulders Priority

Back

1. Chest-Supported Machine Row — 2×8–12
2. Single-Arm Cable Lat Pulldown — 2×10–15

Chest
3. Incline Smith Machine Press — 2×8–12
4. Machine Chest Press — 2×10–12

Shoulders
5. Cable Lateral Raise — 4×12–20
6. Single-Arm Cable Rear Delt Fly — 2×15–20

Biceps
7. Incline Cable Curl — 3×10–15
8. Preacher Curl — 3×10–15

Triceps
9. Overhead Cable Extension — 3×10–15
10. Single-Arm Cable Pushdown — 3×12–15

Optional time-saving supersets

5 + 6: Lateral Raise ↔ Rear Delt Fly
7 + 9: Incline Cable Curl ↔ Overhead Cable Extension
8 + 10: Preacher Curl ↔ Single-Arm Pushdown

Don’t superset the back or chest compounds.

⸻

DAY 6 — LOWER

Quads

1. Hack Squat — 3×8–12
2. Pendulum Squat — 2×10–12
3. Leg Extension — 2×12–15

Hamstrings
4. Lying Leg Curl — 3×10–15

Calves
5. Seated Calf Raise — 4×12–20

Abs
6. Hanging Leg Raise — 3×10–15

⸻

DAY 7 — REST
''';

void main() {
  test('a real notes-app program parses into five training days', () {
    final p = ProgramParser.parse(_realProgram);
    expect(p.days.map((d) => d.name), ['Push', 'Pull', 'Legs', 'Upper', 'Lower']);
    expect(p.restDays, 2);
    expect(p.days.map((d) => d.exercises.length), [6, 8, 7, 10, 6]);
    expect(p.exerciseCount, 37);

    expect(p.days[0].exercises.first, const ParsedExercise('Barbell Bench Press', 4, 4, 6));
    expect(p.days[1].exercises[1], const ParsedExercise('Chest-Supported T-Bar Row', 3, 6, 8));
    expect(p.days[1].exercises[4], const ParsedExercise('EZ-Bar Curl', 3, 6, 10));
    expect(p.days[3].exercises.last, const ParsedExercise('Single-Arm Cable Pushdown', 3, 12, 15));
    expect(p.days[4].exercises.last, const ParsedExercise('Hanging Leg Raise', 3, 10, 15));
  });

  test('section titles, notes and superset hints are ignored', () {
    final p = ProgramParser.parse(_realProgram);
    final names = p.days.expand((d) => d.exercises).map((e) => e.name);
    expect(names.any((n) => n.contains('↔')), isFalse);
    expect(names.any((n) => n.startsWith('Strength')), isFalse);
  });

  test('common hand-written formats', () {
    final p = ProgramParser.parse('''
Push day
- Bench press 3x8-12
• Overhead press: 3 x 6 to 10 reps
Dips 3×12

LEGS:
Squat 5x5
Leg press - 3 X 10–12
''');
    expect(p.days.map((d) => d.name), ['Push', 'Legs']);
    expect(p.days[0].exercises, const [
      ParsedExercise('Bench press', 3, 8, 12),
      ParsedExercise('Overhead press', 3, 6, 10),
      ParsedExercise('Dips', 3, 12, 12),
    ]);
    expect(p.days[1].exercises, const [
      ParsedExercise('Squat', 5, 5, 5),
      ParsedExercise('Leg press', 3, 10, 12),
    ]);
  });

  test('sets and reps separated by a space (a friend\'s program, as pasted)', () {
    final p = ProgramParser.parse('''
Push

Barbell bench press 3 5–8
Incline dumbbell press 3 8–12
Seated shoulder press 2 6–10
Cable lateral raises 3 12–20
Triceps rope pushdown 3 10–15
Overhead cable triceps extension 2 10–15

Pull

Pull-ups or lat pulldown 3 6–10
Chest-supported row 3 6–10
Single-arm cable lat pulldown 2 10–15
Reverse pec deck 3 12–20
Incline dumbbell curls 3 8–12
Hammer curls 2 10–15

Upper

Incline Smith machine press 3 6–10
Seated cable row 3 8–12
Machine chest press 2 8–12
Lat pulldown 2 8–12
Dumbbell lateral raises 3 12–20
Cable biceps curl 2 10–15
Triceps cable extension 2 10–15
''');
    expect(p.days.map((d) => d.name), ['Push', 'Pull', 'Upper']);
    expect(p.days.map((d) => d.exercises.length), [6, 6, 7]);
    expect(p.days[0].exercises.first, const ParsedExercise('Barbell bench press', 3, 5, 8));
    expect(p.days[1].exercises.first, const ParsedExercise('Pull-ups or lat pulldown', 3, 6, 10));
    expect(p.days[2].exercises.last, const ParsedExercise('Triceps cable extension', 2, 10, 15));
  });

  test('"3 sets of 8-12" and single numbers', () {
    final p = ProgramParser.parse('Curl 3 sets of 8-12\nPlank 3 sets 1\nRow 4 10');
    expect(p.days.single.exercises, const [
      ParsedExercise('Curl', 3, 8, 12),
      ParsedExercise('Plank', 3, 1, 1),
      ParsedExercise('Row', 4, 10, 10),
    ]);
  });

  test('a day header with a number is not mistaken for an exercise', () {
    final p = ProgramParser.parse('Day 1 - Push\nBench 3 8\nDay 2 - Pull\nRow 3 8');
    expect(p.days.map((d) => d.name), ['Push', 'Pull']);
  });

  test('exercises with no day header become one day', () {
    final p = ProgramParser.parse('Squat 3x5\nBench 3x5\nRow 3x8');
    expect(p.days.single.name, 'Day 1');
    expect(p.days.single.exercises, hasLength(3));
  });

  test('nothing recognisable gives an empty program', () {
    expect(ProgramParser.parse('hello\nthis is my gym plan').isEmpty, isTrue);
  });

  test('shouted names are tidied, normal ones are kept', () {
    final p = ProgramParser.parse('Day 1 - push\nBARBELL ROW 3x8\nJM Press 3x8');
    expect(p.days.single.name, 'Push');
    expect(p.days.single.exercises.map((e) => e.name), ['Barbell Row', 'JM Press']);
  });
}
