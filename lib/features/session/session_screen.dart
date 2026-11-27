import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../../domain/progression.dart';
import '../shared/exercise_picker.dart';
import 'session_cubit.dart';
import 'set_editor_sheet.dart';

class SessionScreen extends StatelessWidget {
  const SessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => SessionCubit(
        sessionId: sessionId,
        training: sl<TrainingRepository>(),
        settings: sl<SettingsRepository>(),
      ),
      child: const _SessionView(),
    );
  }
}

class _SessionView extends StatelessWidget {
  const _SessionView();

  Future<void> _finish(BuildContext context) async {
    final cubit = context.read<SessionCubit>();
    final s = cubit.state;
    final left = s.totalSets - s.doneSets;
    if (s.doneSets == 0) {
      final ok = await confirm(
        context,
        title: 'Nothing logged yet',
        message: 'Finishing now discards this session.',
        action: 'Discard',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      await cubit.discard();
      if (context.mounted) context.go('/today');
      return;
    }
    if (left > 0) {
      final ok = await confirm(
        context,
        title: 'Finish workout?',
        message:
            '$left planned set${left == 1 ? ' was' : 's were'} not logged and '
            'won’t be saved.',
        action: 'Finish',
      );
      if (!ok || !context.mounted) return;
    }
    final id = s.session!.id;
    final kept = await cubit.finish();
    if (!context.mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    context.go(kept ? '/report/$id?done=1' : '/today');
  }

  Future<void> _menu(BuildContext context, String action) async {
    final cubit = context.read<SessionCubit>();
    switch (action) {
      case 'add':
        final name = await ExercisePicker.show(context, title: 'Add exercise');
        if (name != null) await cubit.addExercise(name);
      case 'discard':
        final ok = await confirm(
          context,
          title: 'Discard this session?',
          message: 'Everything logged in it will be deleted.',
          action: 'Discard',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
        await cubit.discard();
        if (context.mounted) context.go('/today');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return BlocBuilder<SessionCubit, SessionState>(
      builder: (context, state) {
        if (state.missing) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: EmptyState(
                icon: Icons.history_toggle_off,
                title: 'Session not found',
                message: 'It was finished or discarded.',
                action: SecondaryButton(
                  label: 'Back to today',
                  expand: false,
                  onPressed: () => context.go('/today'),
                ),
              ),
            ),
          );
        }
        final session = state.session;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Minimise',
              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
              onPressed: () => context.go('/today'),
            ),
            title: session == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(session.title),
                      _Elapsed(
                        startedAt: session.startedAt,
                        done: state.doneSets,
                        total: state.totalSets,
                      ),
                    ],
                  ),
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) => _menu(context, v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'add', child: Text('Add exercise')),
                  PopupMenuItem(value: 'discard', child: Text('Discard session')),
                ],
              ),
            ],
          ),
          body: state.loading
              ? const SizedBox.shrink()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    Space.gutter,
                    Space.sm,
                    Space.gutter,
                    120,
                  ),
                  children: [
                    _ProgressStrip(state: state),
                    const SizedBox(height: Space.lg),
                    for (final (i, ex) in state.exercises.indexed) ...[
                      Reveal(
                        index: i,
                        child: _ExerciseCard(
                          key: ValueKey(ex.exercise.id),
                          item: ex,
                          isFirst: i == 0,
                          isLast: i == state.exercises.length - 1,
                        ),
                      ),
                      const SizedBox(height: Space.md),
                    ],
                    if (state.exercises.isEmpty)
                      EmptyState(
                        icon: Icons.add_circle_outline,
                        title: 'No exercises yet',
                        message: 'Add the first exercise of this session.',
                        action: SecondaryButton(
                          label: 'Add exercise',
                          icon: Icons.add,
                          expand: false,
                          onPressed: () => _menu(context, 'add'),
                        ),
                      )
                    else
                      SecondaryButton(
                        label: 'Add exercise',
                        icon: Icons.add,
                        onPressed: () => _menu(context, 'add'),
                      ),
                  ],
                ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(
              Space.gutter,
              Space.sm,
              Space.gutter,
              Space.md,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: c.page),
              child: PrimaryButton(
                label: 'Finish workout',
                onPressed: state.loading ? null : () => _finish(context),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "34:12 · 6 of 15 sets", ticking every second.
class _Elapsed extends StatefulWidget {
  const _Elapsed({
    required this.startedAt,
    required this.done,
    required this.total,
  });

  final DateTime startedAt;
  final int done;
  final int total;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _timer = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final elapsed = DateTime.now().difference(widget.startedAt);
    return Text(
      '${Fmt.clock(elapsed)}  ·  ${widget.done} of ${widget.total} sets',
      style: TextStyle(
        fontSize: 13,
        color: c.inkMuted,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// A thin bar of every set in the session; filled = logged, orange =
/// logged and beat last time.
class _ProgressStrip extends StatelessWidget {
  const _ProgressStrip({required this.state});

  final SessionState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cells = [
      for (final e in state.exercises)
        for (final s in e.sets)
          !s.done
              ? c.surfaceRaised
              : e.outcomeOf(s) == SetOutcome.beat
              ? c.accent
              : c.ink,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final (i, color) in cells.indexed) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            Text(
              state.beatSets == 0
                  ? 'Beat a set from last time to light it up'
                  : '${state.beatSets} set${state.beatSets == 1 ? '' : 's'} better than last time',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: state.beatSets == 0 ? c.inkMuted : c.accent,
              ),
            ),
            const Spacer(),
            Text(
              Fmt.volume(state.volume),
              style: AppText.number(c, size: 15).copyWith(color: c.inkMuted),
            ),
          ],
        ),
      ],
    );
  }
}

class _ExerciseCard extends StatefulWidget {
  const _ExerciseCard({
    super.key,
    required this.item,
    required this.isFirst,
    required this.isLast,
  });

  final SessionExercise item;
  final bool isFirst;
  final bool isLast;

  @override
  State<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<_ExerciseCard> {
  SessionExercise get item => widget.item;
  bool get isFirst => widget.isFirst;
  bool get isLast => widget.isLast;

  /// A finished exercise folds to one line so the screen only shows what
  /// is left to do. Tapping it opens it again.
  late bool _collapsed = widget.item.complete;

  @override
  void didUpdateWidget(_ExerciseCard old) {
    super.didUpdateWidget(old);
    if (!old.item.complete && item.complete) {
      // Let the last check-mark land before folding away.
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (mounted && item.complete) setState(() => _collapsed = true);
      });
    }
    if (old.item.complete && !item.complete) _collapsed = false;
  }

  Widget _collapsedCard(BuildContext context) {
    final c = context.colors;
    final beat = item.beatCount;
    return AppCard(
      onTap: () => setState(() => _collapsed = false),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 16, color: c.page),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.exercise.name,
                  style: AppText.body(c).copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 1),
                Text(
                  Fmt.sets(item.sets.map((s) => s.record).toList()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: c.inkMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (beat > 0) ...[
            const SizedBox(width: Space.sm),
            Icon(Icons.arrow_upward_rounded, size: 16, color: c.accent),
            Text(
              '$beat',
              style: AppText.number(c, size: 16).copyWith(color: c.accent),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stallNote(BuildContext context, Stall stall) {
    final c = context.colors;
    final deload = stall.deload;
    final canApply = deload != null &&
        item.sets.any((s) => !s.done) &&
        item.sets.where((s) => !s.done).any((s) => s.weight != deload.weight);
    return Container(
      margin: const EdgeInsets.only(top: Space.sm, right: Space.md),
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.sm),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_flat_rounded, size: 18, color: c.ink),
              const SizedBox(width: 6),
              Text(
                stall.headline,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(stall.advice, style: TextStyle(fontSize: 13, height: 1.4, color: c.inkMuted)),
          if (canApply)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: c.accent,
                ),
                onPressed: () => context.read<SessionCubit>().applyDeload(
                  item.exercise.id,
                  deload,
                ),
                child: Text('Use ${Fmt.set(deload)} today'),
              ),
            )
          else
            const SizedBox(height: Space.xs),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, SessionSet set) async {
    final cubit = context.read<SessionCubit>();
    final result = await SetEditorSheet.show(
      context,
      exerciseName: item.exercise.name,
      setNumber: set.setIndex + 1,
      weight: set.weight,
      reps: set.reps,
      previous: item.previousAt(set.setIndex),
      done: set.done,
      increment: cubit.increment,
      canDelete: item.sets.length > 1,
    );
    if (result == null) return;
    switch (result.action) {
      case SetEditAction.log:
        await cubit.logSet(set, weight: result.weight, reps: result.reps);
        unawaited(HapticFeedback.lightImpact());
      case SetEditAction.save:
        await cubit.savePlanned(set, weight: result.weight, reps: result.reps);
      case SetEditAction.unlog:
        await cubit.unlog(set);
      case SetEditAction.delete:
        await cubit.removeSet(set);
    }
  }

  /// One tap logs the set exactly as planned — the common case. A set with
  /// nothing planned opens the editor instead.
  Future<void> _check(BuildContext context, SessionSet set) async {
    final cubit = context.read<SessionCubit>();
    if (set.done) {
      await cubit.unlog(set);
      return;
    }
    if (set.reps == 0) return _edit(context, set);
    unawaited(HapticFeedback.lightImpact());
    await cubit.logSet(set, weight: set.weight, reps: set.reps);
  }

  Future<void> _menu(BuildContext context, String v) async {
    final cubit = context.read<SessionCubit>();
    switch (v) {
      case 'up':
        await cubit.moveExercise(item.exercise.id, -1);
      case 'down':
        await cubit.moveExercise(item.exercise.id, 1);
      case 'history':
        await context.push('/exercise/${item.exercise.id}');
      case 'remove':
        final ok = await confirm(
          context,
          title: 'Remove ${item.exercise.name}?',
          message: 'Its sets in this session will be deleted.',
          action: 'Remove',
          destructive: true,
        );
        if (ok) await cubit.removeExercise(item.exercise.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prev = item.previous;
    final complete = item.complete;
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: const Cubic(0.2, 0.0, 0.0, 1.0),
      alignment: Alignment.topCenter,
      child: _collapsed ? _collapsedCard(context) : _expanded(context, prev, complete, c),
    );
  }

  Widget _expanded(
    BuildContext context,
    PastPerformance? prev,
    bool complete,
    AppColors c,
  ) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.xs, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.exercise.name,
                  style: AppText.heading(c).copyWith(
                    color: complete ? c.inkMuted : c.ink,
                  ),
                ),
              ),
              Text(
                '${item.repMin}–${item.repMax} reps',
                style: TextStyle(fontSize: 12.5, color: c.inkMuted),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, size: 20, color: c.inkMuted),
                onSelected: (v) => _menu(context, v),
                itemBuilder: (_) => [
                  if (!isFirst)
                    const PopupMenuItem(value: 'up', child: Text('Move up')),
                  if (!isLast)
                    const PopupMenuItem(value: 'down', child: Text('Move down')),
                  const PopupMenuItem(value: 'history', child: Text('History')),
                  const PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: Space.md),
            child: prev == null
                ? Text(item.reason, style: AppText.muted(c).copyWith(fontSize: 13))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Last · ${Fmt.ago(prev.date)}   ',
                              style: TextStyle(color: c.inkFaint),
                            ),
                            TextSpan(text: Fmt.sets(prev.sets)),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 13,
                          color: c.inkMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.reason,
                        style: TextStyle(fontSize: 13, color: c.inkMuted),
                      ),
                    ],
                  ),
          ),
          if (item.stall != null && !complete) _stallNote(context, item.stall!),
          const SizedBox(height: Space.sm),
          for (final set in item.sets)
            _SetRow(
              set: set,
              outcome: set.done ? item.outcomeOf(set) : null,
              onEdit: () => _edit(context, set),
              onCheck: () => _check(context, set),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.read<SessionCubit>().addSet(item.exercise.id),
              style: TextButton.styleFrom(
                foregroundColor: c.inkMuted,
                padding: const EdgeInsets.symmetric(horizontal: Space.xs),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add set', style: TextStyle(fontSize: 14)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.set,
    required this.outcome,
    required this.onEdit,
    required this.onCheck,
  });

  final SessionSet set;
  final SetOutcome? outcome;
  final VoidCallback onEdit;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Planned numbers are readable at arm's length but clearly not yet
    // done: muted ink on a tinted field. Logged numbers are full ink on
    // the card itself, with the check filled.
    final numStyle = AppText.number(c, size: 22).copyWith(
      color: set.done ? c.ink : c.inkMuted,
    );
    final unit = TextStyle(fontSize: 13, color: c.inkFaint);
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '${set.setIndex + 1}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.inkFaint,
              ),
            ),
          ),
          Expanded(
            child: Pressable(
              onTap: onEdit,
              haptic: false,
              scale: 0.98,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                decoration: BoxDecoration(
                  color: set.done ? Colors.transparent : c.surfaceRaised.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
                child: Row(
                  children: [
                    if (set.isBlank)
                      Text('Tap to enter', style: TextStyle(fontSize: 15, color: c.inkFaint))
                    else ...[
                      Text(set.weight > 0 ? Fmt.weight(set.weight) : 'BW', style: numStyle),
                      if (set.weight > 0) ...[const SizedBox(width: 3), Text('kg', style: unit)],
                      const SizedBox(width: Space.md),
                      Text('×', style: unit.copyWith(fontSize: 16)),
                      const SizedBox(width: Space.md),
                      Text('${set.reps}', style: numStyle),
                    ],
                    const Spacer(),
                    if (outcome != null) OutcomeMark(outcome!),
                  ],
                ),
              ),
            ),
          ),
          _CheckButton(done: set.done, onTap: onCheck),
        ],
      ),
    );
  }
}

class _CheckButton extends StatelessWidget {
  const _CheckButton({required this.done, required this.onTap});

  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: done ? 'Logged. Tap to undo' : 'Log set',
      child: Pressable(
        onTap: onTap,
        haptic: false,
        scale: 0.88,
        child: SizedBox(
          width: 56,
          height: 54,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: done ? c.ink : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(color: done ? c.ink : c.inkFaint, width: 1.6),
              ),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: done ? 1 : 0.35,
                child: Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: done ? c.page : c.inkFaint,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
