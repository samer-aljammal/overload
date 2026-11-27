/// Starting programs, so setting up the app takes one tap instead of
/// typing twenty exercise names on a phone keyboard. Every one of them is
/// editable afterwards.
class ProgramTemplate {
  const ProgramTemplate({
    required this.name,
    required this.description,
    required this.days,
  });

  final String name;
  final String description;
  final List<TemplateDay> days;
}

class TemplateDay {
  const TemplateDay(this.name, this.exercises);

  final String name;
  final List<TemplateExercise> exercises;
}

class TemplateExercise {
  const TemplateExercise(this.name, this.sets, this.repMin, this.repMax);

  final String name;
  final int sets;
  final int repMin;
  final int repMax;
}

const programTemplates = [
  ProgramTemplate(
    name: 'Push / Pull / Legs',
    description: '3 days on a loop. Run it 3 or 6 times a week.',
    days: [
      TemplateDay('Push', [
        TemplateExercise('Bench press', 3, 6, 10),
        TemplateExercise('Overhead press', 3, 6, 10),
        TemplateExercise('Incline dumbbell press', 3, 8, 12),
        TemplateExercise('Lateral raise', 3, 12, 15),
        TemplateExercise('Triceps pushdown', 3, 10, 15),
      ]),
      TemplateDay('Pull', [
        TemplateExercise('Deadlift', 2, 4, 6),
        TemplateExercise('Pull-up', 3, 6, 10),
        TemplateExercise('Barbell row', 3, 6, 10),
        TemplateExercise('Face pull', 3, 12, 15),
        TemplateExercise('Biceps curl', 3, 8, 12),
      ]),
      TemplateDay('Legs', [
        TemplateExercise('Squat', 3, 5, 8),
        TemplateExercise('Romanian deadlift', 3, 8, 10),
        TemplateExercise('Leg press', 3, 10, 12),
        TemplateExercise('Leg curl', 3, 10, 15),
        TemplateExercise('Calf raise', 3, 10, 15),
      ]),
    ],
  ),
  ProgramTemplate(
    name: 'Upper / Lower',
    description: '4 days: two upper, two lower.',
    days: [
      TemplateDay('Upper A', [
        TemplateExercise('Bench press', 3, 5, 8),
        TemplateExercise('Barbell row', 3, 6, 10),
        TemplateExercise('Overhead press', 3, 8, 10),
        TemplateExercise('Lat pulldown', 3, 8, 12),
        TemplateExercise('Biceps curl', 2, 10, 12),
      ]),
      TemplateDay('Lower A', [
        TemplateExercise('Squat', 3, 5, 8),
        TemplateExercise('Romanian deadlift', 3, 8, 10),
        TemplateExercise('Leg curl', 3, 10, 12),
        TemplateExercise('Calf raise', 3, 10, 15),
      ]),
      TemplateDay('Upper B', [
        TemplateExercise('Incline dumbbell press', 3, 8, 12),
        TemplateExercise('Pull-up', 3, 6, 10),
        TemplateExercise('Seated cable row', 3, 10, 12),
        TemplateExercise('Lateral raise', 3, 12, 15),
        TemplateExercise('Triceps pushdown', 2, 10, 15),
      ]),
      TemplateDay('Lower B', [
        TemplateExercise('Deadlift', 2, 4, 6),
        TemplateExercise('Leg press', 3, 10, 12),
        TemplateExercise('Walking lunge', 3, 10, 12),
        TemplateExercise('Leg extension', 3, 12, 15),
      ]),
    ],
  ),
  ProgramTemplate(
    name: 'Full body A / B',
    description: '2 workouts, alternated. Good for 3 days a week.',
    days: [
      TemplateDay('Full body A', [
        TemplateExercise('Squat', 3, 5, 8),
        TemplateExercise('Bench press', 3, 5, 8),
        TemplateExercise('Barbell row', 3, 6, 10),
        TemplateExercise('Biceps curl', 2, 10, 12),
      ]),
      TemplateDay('Full body B', [
        TemplateExercise('Deadlift', 2, 4, 6),
        TemplateExercise('Overhead press', 3, 6, 10),
        TemplateExercise('Pull-up', 3, 6, 10),
        TemplateExercise('Triceps pushdown', 2, 10, 15),
      ]),
    ],
  ),
];
