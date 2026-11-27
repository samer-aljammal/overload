import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';

/// Search your exercises or type a new one. Returns the chosen name; the
/// caller turns it into an exercise with `findOrCreateExercise`, so
/// picking an existing one keeps its history.
class ExercisePicker extends StatefulWidget {
  const ExercisePicker({super.key, required this.title});

  final String title;

  static Future<String?> show(BuildContext context, {required String title}) =>
      showAppSheet<String>(
        context,
        builder: (_) => ExercisePicker(title: title),
      );

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final height = MediaQuery.sizeOf(context).height * 0.7;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: AppText.heading(c)),
          const SizedBox(height: Space.md),
          TextField(
            controller: _query,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Search or type a new exercise',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) Navigator.pop(context, v.trim());
            },
          ),
          const SizedBox(height: Space.sm),
          Expanded(
            child: StreamBuilder<List<Exercise>>(
              stream: sl<TrainingRepository>().watchExercises(),
              builder: (context, snap) {
                final q = _query.text.trim().toLowerCase();
                final all = snap.data ?? const <Exercise>[];
                final matches = all
                    .where((e) => e.name.toLowerCase().contains(q))
                    .toList();
                final exact = all.any((e) => e.name.toLowerCase() == q);
                return ListView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (q.isNotEmpty && !exact)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.add_circle_outline, color: c.accent),
                        title: Text(
                          'Create “${_query.text.trim()}”',
                          style: TextStyle(
                            color: c.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => Navigator.pop(context, _query.text.trim()),
                      ),
                    for (final e in matches)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.name, style: AppText.body(c)),
                        onTap: () => Navigator.pop(context, e.name),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
