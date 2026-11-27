import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/body_repository.dart';
import '../../data/settings_repository.dart';
import '../../domain/progression.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';
import '../../domain/progress_stats.dart';
import 'bodyweight_sheet.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = sl<TrainingRepository>();
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<Map<String, List<PastPerformance>>>(
          stream: repo.watchPerformances(),
          builder: (context, perf) {
            return StreamBuilder<List<Exercise>>(
              stream: repo.watchExercises(),
              builder: (context, ex) {
                return StreamBuilder<List<SessionSummary>>(
                  stream: repo.watchHistory(),
                  builder: (context, history) {
                   return StreamBuilder<List<ProgramDay>>(
                    stream: repo.watchDays(),
                    builder: (context, days) {
                    if (!perf.hasData || !ex.hasData || !history.hasData) {
                      return const SizedBox.shrink();
                    }
                    final now = DateTime.now();
                    final trends = ProgressStats.trends(
                      perf.data!,
                      {for (final e in ex.data!) e.id: e},
                      now,
                      repMins: {
                        for (final d in days.data ?? const <ProgramDay>[])
                          for (final e in d.exercises) e.exercise.id: e.repMin,
                      },
                      increment: sl<SettingsRepository>().increment,
                    );
                    final stalled = trends.where((t) => t.stall != null).toList();
                    final overall = ProgressStats.overallChange(trends);
                    final sessions = ProgressStats.sessionsInWindow(history.data!, now);
                    final weeks = ProgressStats.weeklyVolume(history.data!, now);

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Space.gutter,
                        Space.lg,
                        Space.gutter,
                        Space.xxl,
                      ),
                      children: [
                        Text('LAST 8 WEEKS', style: AppText.label(c)),
                        const SizedBox(height: 4),
                        Text('Progress', style: AppText.title(c)),
                        const SizedBox(height: Space.lg),
                        if (trends.isEmpty)
                          const AppCard(
                            child: EmptyState(
                              icon: Icons.show_chart,
                              title: 'Nothing to chart yet',
                              message: 'Finish a couple of sessions and your '
                                  'progress shows up here.',
                            ),
                          )
                        else ...[
                          Reveal(
                            child: _Hero(
                              change: overall,
                              sessions: sessions,
                              exercises: trends.where((t) => t.change != null).length,
                            ),
                          ),
                          const SizedBox(height: Space.md),
                          Reveal(
                            index: 1,
                            child: AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SectionLabel(
                                    'Weekly volume',
                                    trailing: Text(
                                      Fmt.volume(weeks.last.volume),
                                      style: AppText.number(c, size: 15),
                                    ),
                                  ),
                                  const SizedBox(height: Space.sm),
                                  WeeklyBars(weeks: weeks),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: Space.md),
                        const Reveal(index: 2, child: _BodyweightCard()),
                        if (stalled.isNotEmpty) ...[
                          const SizedBox(height: Space.xl),
                          SectionLabel(
                            'Stalled',
                            trailing: Text(
                              'no new best in ${Progression.stallAfter}+ sessions',
                              style: TextStyle(fontSize: 12.5, color: c.inkMuted),
                            ),
                          ),
                          Reveal(
                            index: 3,
                            child: AppCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.lg,
                                vertical: Space.xs,
                              ),
                              child: Column(
                                children: [
                                  for (final (i, t) in stalled.indexed)
                                    _StallRow(trend: t, last: i == stalled.length - 1),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (trends.isNotEmpty) ...[
                          const SizedBox(height: Space.xl),
                          const SectionLabel('Exercises'),
                          for (final (i, t) in trends.indexed)
                            Reveal(index: 4 + i, child: _TrendRow(trend: t)),
                        ],
                      ],
                    );
                    },
                   );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.change,
    required this.sessions,
    required this.exercises,
  });

  final double? change;
  final int sessions;
  final int exercises;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final up = (change ?? 0) > 0.0005;
    return AppCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('STRENGTH', style: AppText.label(c)),
          const SizedBox(height: Space.md),
          if (change == null)
            Text('—', style: AppText.display(c))
          else
            AnimatedNumber(
              value: change!,
              animateFromZero: true,
              format: Fmt.percent,
              style: AppText.display(c).copyWith(
                fontSize: 52,
                color: up ? c.accent : c.ink,
              ),
            ),
          const SizedBox(height: Space.sm),
          Text(
            change == null
                ? 'Train each exercise twice to see a trend.'
                : 'Average change in your best set, across $exercises '
                      'exercise${exercises == 1 ? '' : 's'}.',
            style: AppText.muted(c),
          ),
          const SizedBox(height: Space.lg),
          Text(
            '$sessions session${sessions == 1 ? '' : 's'} in 8 weeks'
            '  ·  ${(sessions / 8).toStringAsFixed(1)} a week',
            style: TextStyle(fontSize: 13, color: c.inkFaint),
          ),
        ],
      ),
    );
  }
}

class _BodyweightCard extends StatelessWidget {
  const _BodyweightCard();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return StreamBuilder<List<BodyweightEntry>>(
      stream: sl<BodyRepository>().watchEntries(),
      builder: (context, snap) {
        final entries = snap.data ?? const <BodyweightEntry>[];
        final change = ProgressStats.bodyweightChange(entries, DateTime.now());
        final recent = entries.length > 20
            ? entries.sublist(entries.length - 20)
            : entries;
        return AppCard(
          onTap: () => BodyweightSheet.open(context),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BODYWEIGHT', style: AppText.label(c)),
                    const SizedBox(height: Space.sm),
                    if (entries.isEmpty)
                      Text('Log your first weigh-in', style: AppText.body(c))
                    else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            Fmt.weight(entries.last.weight),
                            style: AppText.number(c, size: 30),
                          ),
                          const SizedBox(width: 4),
                          Text('kg', style: TextStyle(fontSize: 14, color: c.inkMuted)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        change == null
                            ? Fmt.day(entries.last.date)
                            : '${change >= 0 ? '+' : '−'}${Fmt.weight(double.parse(change.abs().toStringAsFixed(1)))} kg in 30 days',
                        style: TextStyle(fontSize: 13, color: c.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (recent.length >= 2)
                Sparkline(
                  values: recent.map((e) => e.weight).toList(),
                  width: 90,
                  height: 36,
                ),
              const SizedBox(width: Space.md),
              Icon(Icons.add_circle_outline, color: c.accent),
            ],
          ),
        );
      },
    );
  }
}

class _StallRow extends StatelessWidget {
  const _StallRow({required this.trend, required this.last});

  final ExerciseTrend trend;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final stall = trend.stall!;
    return Pressable(
      onTap: () => context.push('/exercise/${trend.exercise.id}'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Icon(Icons.trending_flat_rounded, size: 20, color: c.inkMuted),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trend.exercise.name,
                    style: AppText.body(c).copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    stall.deload == null
                        ? 'Stuck at ${Fmt.set(stall.record)} · ${stall.sessions} sessions'
                        : 'Stuck at ${Fmt.set(stall.record)} · try ${Fmt.set(stall.deload!)}',
                    style: TextStyle(fontSize: 13, color: c.inkMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: c.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.trend});

  final ExerciseTrend trend;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final change = trend.change;
    final up = (change ?? 0) > 0.0005;
    final best = trend.latest.best;
    final last = trend.performances.length > 12
        ? trend.performances.sublist(trend.performances.length - 12)
        : trend.performances;
    return Pressable(
      onTap: () => context.push('/exercise/${trend.exercise.id}'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trend.exercise.name,
                    style: AppText.body(c).copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${best == null ? '' : 'Best ${Fmt.set(best)}'}  ·  ${Fmt.ago(trend.latest.date)}',
                    style: TextStyle(fontSize: 13, color: c.inkMuted),
                  ),
                ],
              ),
            ),
            Sparkline(
              values: last.map((p) => p.bestScore).toList(),
              highlight: up,
            ),
            SizedBox(
              width: 64,
              child: Text(
                change == null ? '—' : Fmt.percent(change),
                textAlign: TextAlign.right,
                style: AppText.number(c, size: 16).copyWith(
                  color: up ? c.accent : c.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
