import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../../domain/progression.dart';

enum _Metric { best, weight, volume }

class ExerciseProgressScreen extends StatefulWidget {
  const ExerciseProgressScreen({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  State<ExerciseProgressScreen> createState() => _ExerciseProgressScreenState();
}

class _ExerciseProgressScreenState extends State<ExerciseProgressScreen> {
  _Metric _metric = _Metric.best;

  TrainingRepository get _repo => sl<TrainingRepository>();

  Future<void> _rename(Exercise e) async {
    final name = await promptText(context, title: 'Rename exercise', initial: e.name);
    if (name != null) await _repo.renameExercise(e.id, name);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return StreamBuilder<List<Exercise>>(
      stream: _repo.watchExercises(),
      builder: (context, ex) {
        final exercise = ex.data?.firstWhereOrNull((e) => e.id == widget.exerciseId);
        return Scaffold(
          appBar: AppBar(
            actions: [
              if (exercise != null)
                IconButton(
                  tooltip: 'Rename',
                  icon: Icon(Icons.edit_outlined, color: c.inkMuted, size: 20),
                  onPressed: () => _rename(exercise),
                ),
            ],
          ),
          body: StreamBuilder<Map<String, List<PastPerformance>>>(
            stream: _repo.watchPerformances(),
            builder: (context, snap) {
              if (!snap.hasData || exercise == null) return const SizedBox.shrink();
              final perf = snap.data![widget.exerciseId] ?? const <PastPerformance>[];
              return StreamBuilder<List<ProgramDay>>(
                stream: _repo.watchDays(),
                builder: (context, days) {
                  final planned = days.data
                      ?.expand((d) => d.exercises)
                      .firstWhereOrNull((e) => e.exercise.id == widget.exerciseId);
                  final stall = Progression.detectStall(
                    perf.map((p) => p.sets).toList(),
                    repMin: planned?.repMin ?? 8,
                    increment: sl<SettingsRepository>().increment,
                  );
                  return _body(context, exercise, perf, stall);
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    Exercise exercise,
    List<PastPerformance> perf,
    Stall? stall,
  ) {
    final c = context.colors;
    final bodyweight = perf.isNotEmpty && perf.every((p) => p.topWeight <= 0);

    if (perf.isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        children: [
          Text(exercise.name, style: AppText.title(c)),
          const EmptyState(
            icon: Icons.show_chart,
            title: 'No sessions yet',
            message: 'Log this exercise in a workout to start its history.',
          ),
        ],
      );
    }

    double value(PastPerformance p) => switch (_metric) {
      _Metric.best => p.bestScore,
      _Metric.weight => p.topWeight,
      _Metric.volume => p.volume,
    };
    String format(double v) => switch (_metric) {
      _Metric.best => bodyweight ? '${v.round()}' : Fmt.weight(v.roundToDouble()),
      _Metric.weight => Fmt.weight(v),
      _Metric.volume => Fmt.volume(v),
    };

    final bestEver = Progression.bestSet(perf.map((p) => p.best!).toList())!;
    // The trophy marks the session that first set the record, not every
    // later session that tied it.
    final recordSession = perf
        .firstWhere(
          (p) => Progression.score(p.best!) == Progression.score(bestEver),
        )
        .sessionId;
    final heaviest = perf.map((p) => p.topWeight).max;
    final mostVolume = perf.reduce((a, b) => b.volume > a.volume ? b : a);
    final first = perf.first.bestScore;
    final change = Progression.change(first, perf.last.bestScore);

    final metrics = bodyweight
        ? const [(_Metric.best, 'Best reps')]
        : const [
            (_Metric.best, 'Est. max'),
            (_Metric.weight, 'Top weight'),
            (_Metric.volume, 'Volume'),
          ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xxl),
      children: [
        Text(exercise.name, style: AppText.title(c)),
        const SizedBox(height: Space.xs),
        Text(
          '${perf.length} session${perf.length == 1 ? '' : 's'} since ${Fmt.shortDate(perf.first.date)}'
          '${change == null || perf.length < 2 ? '' : '  ·  ${Fmt.percent(change)} overall'}',
          style: AppText.muted(c),
        ),
        if (stall != null) ...[
          const SizedBox(height: Space.lg),
          AppCard(
            color: c.surfaceRaised,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.trending_flat_rounded, size: 20, color: c.ink),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${stall.headline} (best ${Fmt.set(stall.record)})',
                        style: TextStyle(fontWeight: FontWeight.w600, color: c.ink, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(stall.advice, style: TextStyle(fontSize: 13.5, height: 1.4, color: c.inkMuted)),
                      if (stall.deload != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Next session start this exercise and tap “Use ${Fmt.set(stall.deload!)} today”.',
                          style: TextStyle(fontSize: 12.5, color: c.inkFaint),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Space.xl),
        if (metrics.length > 1)
          _Segments(
            labels: metrics.map((m) => m.$2).toList(),
            index: metrics.indexWhere((m) => m.$1 == _metric),
            onChanged: (i) => setState(() => _metric = metrics[i].$1),
          ),
        const SizedBox(height: Space.lg),
        TrendChart(
          key: ValueKey(_metric),
          points: [for (final p in perf) (date: p.date, value: value(p))],
          format: format,
        ),
        if (_metric == _Metric.best && !bodyweight)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              'Estimated one-rep max from your best set each session (Epley). '
              'A way to compare 100×5 with 90×8, not a promise.',
              style: TextStyle(fontSize: 12, color: c.inkFaint),
            ),
          ),
        const SizedBox(height: Space.xl),
        const SectionLabel('Records'),
        Row(
          children: [
            Expanded(child: _Record(label: 'Best set', value: Fmt.set(bestEver))),
            const SizedBox(width: Space.sm),
            if (!bodyweight) ...[
              Expanded(child: _Record(label: 'Heaviest', value: Fmt.kg(heaviest))),
              const SizedBox(width: Space.sm),
              Expanded(child: _Record(label: 'Most volume', value: Fmt.volume(mostVolume.volume))),
            ],
          ],
        ),
        const SizedBox(height: Space.xl),
        const SectionLabel('History'),
        for (final (i, p) in perf.reversed.indexed)
          Reveal(
            index: i,
            child: Pressable(
              onTap: () => context.push('/report/${p.sessionId}'),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(Fmt.day(p.date), style: TextStyle(fontSize: 14, color: c.inkMuted)),
                    ),
                    Expanded(
                      child: Text(
                        Fmt.sets(p.sets),
                        style: TextStyle(
                          fontSize: 14,
                          color: c.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (p.sessionId == recordSession)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.sm),
                        child: Icon(Icons.emoji_events_outlined, size: 16, color: c.accent),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({required this.label, required this.value});

  final String label;
  final String value;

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
            child: Text(value, style: AppText.number(c, size: 19)),
          ),
        ],
      ),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments({
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Stack(
        children: [
          SlidingSelection(
            index: index,
            count: labels.length,
            child: Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.sm + 1),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, l) in labels.indexed)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: Center(
                      child: Text(
                        l,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                          color: i == index ? c.ink : c.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
