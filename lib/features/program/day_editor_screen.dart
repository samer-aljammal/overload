import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../shared/exercise_picker.dart';

class DayEditorScreen extends StatelessWidget {
  const DayEditorScreen({super.key, required this.dayId});

  final String dayId;

  TrainingRepository get _repo => sl<TrainingRepository>();

  Future<void> _add(BuildContext context) async {
    final name = await ExercisePicker.show(context, title: 'Add exercise');
    if (name == null) return;
    final exercise = await _repo.findOrCreateExercise(name);
    await _repo.addExerciseToDay(dayId: dayId, exerciseId: exercise.id);
  }

  Future<void> _menu(BuildContext context, ProgramDay day, String v) async {
    switch (v) {
      case 'rename':
        final name = await promptText(context, title: 'Rename day', initial: day.name);
        if (name != null) await _repo.renameDay(day.id, name);
      case 'delete':
        final ok = await confirm(
          context,
          title: 'Delete ${day.name}?',
          message: 'Past sessions of this day stay in your history.',
          action: 'Delete',
          destructive: true,
        );
        if (!ok) return;
        await _repo.deleteDay(day.id);
        if (context.mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return StreamBuilder<List<ProgramDay>>(
      stream: _repo.watchDays(),
      builder: (context, snap) {
        final day = snap.data?.firstWhereOrNull((d) => d.id == dayId);
        if (day == null) return Scaffold(appBar: AppBar());
        return Scaffold(
          appBar: AppBar(
            title: Text(day.name),
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) => _menu(context, day, v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename day')),
                  PopupMenuItem(value: 'delete', child: Text('Delete day')),
                ],
              ),
            ],
          ),
          body: day.exercises.isEmpty
              ? Center(
                  child: EmptyState(
                    icon: Icons.fitness_center_outlined,
                    title: 'No exercises',
                    message: 'Add what you do on ${day.name}, in the order you do it.',
                    action: PrimaryButton(
                      label: 'Add exercise',
                      icon: Icons.add,
                      expand: false,
                      onPressed: () => _add(context),
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    Space.gutter,
                    Space.sm,
                    Space.gutter,
                    Space.xxl,
                  ),
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, _, _) =>
                      Material(color: Colors.transparent, child: child),
                  itemCount: day.exercises.length,
                  onReorderItem: (from, to) {
                    final ids = day.exercises.map((e) => e.id).toList();
                    ids.insert(to, ids.removeAt(from));
                    _repo.reorderDayExercises(ids);
                  },
                  footer: Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: SecondaryButton(
                      label: 'Add exercise',
                      icon: Icons.add,
                      onPressed: () => _add(context),
                    ),
                  ),
                  itemBuilder: (context, i) {
                    final e = day.exercises[i];
                    return Padding(
                      key: ValueKey(e.id),
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: Reveal(
                        index: i,
                        child: AppCard(
                          onTap: () => _PlanSheet.show(context, e),
                          padding: const EdgeInsets.fromLTRB(
                            Space.xs,
                            Space.md,
                            Space.lg,
                            Space.md,
                          ),
                          child: Row(
                            children: [
                              ReorderableDragStartListener(
                                index: i,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                                  child: Icon(Icons.drag_indicator, color: c.inkFaint),
                                ),
                              ),
                              Expanded(
                                child: Text(e.exercise.name, style: AppText.body(c).copyWith(fontWeight: FontWeight.w600)),
                              ),
                              Text(
                                '${e.sets} × ${e.rangeLabel}',
                                style: AppText.number(c, size: 17).copyWith(color: c.inkMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

/// Sets and rep range for one planned exercise.
class _PlanSheet extends StatefulWidget {
  const _PlanSheet({required this.item});

  final DayExercise item;

  static Future<void> show(BuildContext context, DayExercise item) =>
      showAppSheet<void>(context, builder: (_) => _PlanSheet(item: item));

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  late int _sets = widget.item.sets;
  late int _min = widget.item.repMin;
  late int _max = widget.item.repMax;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final repo = sl<TrainingRepository>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.item.exercise.name, style: AppText.heading(c)),
        const SizedBox(height: 2),
        Text(
          'Add reps until every set reaches $_max, then the app suggests more weight.',
          style: AppText.muted(c),
        ),
        const SizedBox(height: Space.xl),
        _Counter(
          label: 'Sets',
          value: _sets,
          min: 1,
          max: 10,
          onChanged: (v) => setState(() => _sets = v),
        ),
        _Counter(
          label: 'Lowest reps',
          value: _min,
          min: 1,
          max: _max,
          onChanged: (v) => setState(() => _min = v),
        ),
        _Counter(
          label: 'Top of range',
          value: _max,
          min: _min,
          max: 50,
          onChanged: (v) => setState(() => _max = v),
        ),
        const SizedBox(height: Space.xl),
        PrimaryButton(
          label: 'Save',
          onPressed: () async {
            await repo.updateDayExercise(
              widget.item.id,
              sets: _sets,
              repMin: _min,
              repMax: _max,
            );
            if (context.mounted) Navigator.pop(context);
          },
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () async {
            await repo.removeDayExercise(widget.item.id);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text('Remove from day', style: TextStyle(color: c.danger)),
        ),
      ],
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget button(IconData icon, int next, bool enabled) => Pressable(
      onTap: enabled ? () => onChanged(next) : null,
      scale: 0.9,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
        child: Icon(icon, color: enabled ? c.ink : c.inkFaint),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.body(c))),
          button(Icons.remove_rounded, value - 1, value > min),
          SizedBox(
            width: 56,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppText.number(c, size: 24),
            ),
          ),
          button(Icons.add_rounded, value + 1, value < max),
        ],
      ),
    );
  }
}
