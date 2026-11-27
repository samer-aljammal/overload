import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../../domain/progression.dart';

class _ExerciseReport {
  _ExerciseReport({
    required this.exercise,
    required this.sets,
    required this.previous,
    required this.isScorePr,
    required this.isWeightPr,
  });

  final Exercise exercise;
  final List<SetRecord> sets;
  final PastPerformance? previous;
  final bool isScorePr;
  final bool isWeightPr;

  SetOutcome outcomeAt(int i) => Progression.compare(
    sets[i],
    previous != null && i < previous!.sets.length ? previous!.sets[i] : null,
  );

  int get beat =>
      List.generate(sets.length, outcomeAt).where((o) => o == SetOutcome.beat).length;

  double get volume => Progression.volume(sets);
}

class _Report {
  _Report({
    required this.title,
    required this.startedAt,
    required this.finishedAt,
    required this.exercises,
    required this.previousVolume,
  });

  final String title;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final List<_ExerciseReport> exercises;
  final double? previousVolume;

  int get sets => exercises.fold(0, (n, e) => n + e.sets.length);
  int get beat => exercises.fold(0, (n, e) => n + e.beat);
  double get volume => exercises.fold(0, (v, e) => v + e.volume);
  List<_ExerciseReport> get records =>
      exercises.where((e) => e.isScorePr || e.isWeightPr).toList();
}

Future<_Report?> _load(String id) async {
  final repo = sl<TrainingRepository>();
  final session = await repo.session(id);
  if (session == null) return null;
  final sets = await repo.watchSessionSets(id).first;
  final names = await repo.exercisesById();
  final all = await repo.watchPerformances().first;
  final history = await repo.watchHistory().first;

  final grouped = groupBy(sets.where((s) => s.done), (SessionSet s) => s.exerciseId);
  final exercises = <_ExerciseReport>[];
  for (final entry in grouped.entries) {
    final records = entry.value.map((s) => s.record).toList();
    final before = (all[entry.key] ?? const <PastPerformance>[])
        .where((p) => p.date.isBefore(session.startedAt))
        .toList();
    final bestBefore = before.map((p) => p.bestScore).maxOrNull;
    final heaviestBefore = before.map((p) => p.topWeight).maxOrNull;
    final now = PastPerformance(sessionId: id, date: session.startedAt, sets: records);
    exercises.add(
      _ExerciseReport(
        exercise: names[entry.key] ?? Exercise(id: entry.key, name: 'Exercise'),
        sets: records,
        previous: before.lastOrNull,
        // A record needs something to beat: the first session of a lift
        // is a baseline, not a PR.
        isScorePr: bestBefore != null && now.bestScore > bestBefore,
        isWeightPr: heaviestBefore != null && now.topWeight > heaviestBefore,
      ),
    );
  }

  final previousSameDay = history.firstWhereOrNull(
    (s) =>
        s.id != id &&
        s.startedAt.isBefore(session.startedAt) &&
        (session.dayId != null ? s.dayId == session.dayId : s.title == session.title),
  );

  return _Report(
    title: session.title,
    startedAt: session.startedAt,
    finishedAt: session.finishedAt,
    exercises: exercises,
    previousVolume: previousSameDay?.volume,
  );
}

/// The end-of-workout screen, and the read-only view of any past session.
class SessionReportScreen extends StatelessWidget {
  const SessionReportScreen({
    super.key,
    required this.sessionId,
    this.justFinished = false,
  });

  final String sessionId;
  final bool justFinished;

  Future<void> _delete(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Delete this session?',
      message: 'Its sets leave your history and charts. This can’t be undone.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    await sl<TrainingRepository>().deleteSession(sessionId);
    if (context.mounted) context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        leading: justFinished
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => context.go('/today'),
              )
            : null,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz),
            onSelected: (_) => _delete(context),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('Delete session')),
            ],
          ),
        ],
      ),
      body: FutureBuilder<_Report?>(
        future: _load(sessionId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          final r = snap.data;
          if (r == null) {
            return const Center(
              child: EmptyState(
                icon: Icons.history_toggle_off,
                title: 'Session not found',
                message: 'It may have been deleted.',
              ),
            );
          }
          final duration = r.finishedAt?.difference(r.startedAt);
          final volumeChange = r.previousVolume == null
              ? null
              : Progression.change(r.previousVolume!, r.volume);
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.gutter,
              0,
              Space.gutter,
              Space.xxl,
            ),
            children: [
              Reveal(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      justFinished ? 'WORKOUT DONE' : Fmt.day(r.startedAt).toUpperCase(),
                      style: AppText.label(c),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(r.title, style: AppText.display(c)),
                    const SizedBox(height: Space.sm),
                    Text(
                      [
                        if (justFinished) Fmt.day(r.startedAt),
                        if (duration != null) Fmt.duration(duration),
                        '${r.exercises.length} exercise${r.exercises.length == 1 ? '' : 's'}',
                      ].join('  ·  '),
                      style: AppText.muted(c),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.xl),
              Reveal(
                index: 1,
                child: Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        label: 'Sets beaten',
                        value: '${r.beat}',
                        sub: 'of ${r.sets}',
                        highlight: r.beat > 0,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: _Stat(
                        label: 'Volume',
                        value: Fmt.volume(r.volume),
                        sub: volumeChange == null
                            ? 'first time'
                            : '${Fmt.percent(volumeChange)} vs last',
                        highlight: (volumeChange ?? 0) > 0,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: _Stat(
                        label: 'Records',
                        value: '${r.records.length}',
                        sub: r.records.isEmpty ? 'this time' : 'new',
                        highlight: r.records.isNotEmpty,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.xl),
              for (final (i, e) in r.exercises.indexed) ...[
                Reveal(index: 2 + i, child: _ExerciseBlock(e: e)),
                const SizedBox(height: Space.md),
              ],
              if (justFinished) ...[
                const SizedBox(height: Space.md),
                PrimaryButton(label: 'Done', onPressed: () => context.go('/today')),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.sub,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String sub;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppText.label(c).copyWith(fontSize: 10.5)),
          const SizedBox(height: Space.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppText.number(c, size: 26).copyWith(
                color: highlight ? c.accent : c.ink,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(sub, style: TextStyle(fontSize: 12, color: c.inkMuted)),
        ],
      ),
    );
  }
}

class _ExerciseBlock extends StatelessWidget {
  const _ExerciseBlock({required this.e});

  final _ExerciseReport e;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: () => context.push('/exercise/${e.exercise.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(e.exercise.name, style: AppText.heading(c))),
              if (e.isScorePr)
                const Tag('Best set ever', highlight: true, icon: Icons.emoji_events_outlined)
              else if (e.isWeightPr)
                const Tag('Heaviest ever', highlight: true, icon: Icons.emoji_events_outlined),
            ],
          ),
          const SizedBox(height: Space.md),
          for (final (i, s) in e.sets.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(fontSize: 13, color: c.inkFaint, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(Fmt.set(s), style: AppText.number(c, size: 18)),
                  const SizedBox(width: Space.md),
                  if (e.previous != null && i < e.previous!.sets.length)
                    Text(
                      'was ${Fmt.set(e.previous!.sets[i])}',
                      style: TextStyle(fontSize: 13, color: c.inkFaint),
                    ),
                  const Spacer(),
                  OutcomeMark(e.outcomeAt(i), size: 17),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
