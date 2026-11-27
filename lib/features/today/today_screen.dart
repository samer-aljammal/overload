import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = sl<TrainingRepository>();
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<SessionRow?>(
          stream: repo.watchActiveSession(),
          builder: (context, active) {
            return StreamBuilder<List<ProgramDay>>(
              stream: repo.watchDays(),
              builder: (context, days) {
                return StreamBuilder<List<SessionSummary>>(
                  stream: repo.watchHistory(),
                  builder: (context, history) {
                    if (!days.hasData || !history.hasData) {
                      return const SizedBox.shrink();
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Space.gutter,
                        Space.lg,
                        Space.gutter,
                        Space.xxl,
                      ),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_weekday(), style: AppText.label(c)),
                                  const SizedBox(height: 4),
                                  Text('Train', style: AppText.title(c)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Settings',
                              onPressed: () => context.push('/settings'),
                              icon: Icon(Icons.tune_rounded, color: c.inkMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                        Reveal(
                          child: active.data != null
                              ? _ResumeCard(session: active.data!)
                              : _NextUp(
                                  days: days.data!,
                                  history: history.data!,
                                ),
                        ),
                        const SizedBox(height: Space.xl),
                        Reveal(
                          index: 1,
                          child: _ThisWeek(history: history.data!),
                        ),
                        const SizedBox(height: Space.xl),
                        if (history.data!.isNotEmpty) ...[
                          const SectionLabel('Recent sessions'),
                          for (final (i, s) in history.data!.take(8).indexed)
                            Reveal(
                              index: 2 + i,
                              child: _HistoryRow(summary: s),
                            ),
                        ],
                      ],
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

  static String _weekday() {
    const names = [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ];
    final now = DateTime.now();
    return '${names[now.weekday - 1]} ${Fmt.shortDate(now).toUpperCase()}';
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.session});

  final SessionRow session;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final minutes = DateTime.now().difference(session.startedAt);
    return AppCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: c.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: Space.sm),
              Text('IN PROGRESS', style: AppText.label(c).copyWith(color: c.accent)),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(session.title, style: AppText.display(c).copyWith(fontSize: 38)),
          const SizedBox(height: Space.xs),
          Text('Started ${Fmt.duration(minutes)} ago', style: AppText.muted(c)),
          const SizedBox(height: Space.xl),
          PrimaryButton(
            label: 'Resume',
            icon: Icons.play_arrow_rounded,
            onPressed: () => context.push('/session/${session.id}'),
          ),
        ],
      ),
    );
  }
}

class _NextUp extends StatelessWidget {
  const _NextUp({required this.days, required this.history});

  final List<ProgramDay> days;
  final List<SessionSummary> history;

  Future<void> _start(BuildContext context, ProgramDay day) async {
    final id = await sl<TrainingRepository>().startSession(
      day,
      increment: sl<SettingsRepository>().increment,
    );
    if (context.mounted) await context.push('/session/$id');
  }

  Future<void> _startEmpty(BuildContext context) async {
    final id = await sl<TrainingRepository>().startEmptySession('Workout');
    if (context.mounted) await context.push('/session/$id');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (days.isEmpty) {
      return AppCard(
        child: EmptyState(
          icon: Icons.view_agenda_outlined,
          title: 'No program yet',
          message: 'Set up your split so each session starts pre-filled '
              'with last time’s numbers.',
          action: PrimaryButton(
            label: 'Set up program',
            expand: false,
            onPressed: () => context.go('/program'),
          ),
        ),
      );
    }

    final lastWithDay = history.firstWhere(
      (s) => s.dayId != null && days.any((d) => d.id == s.dayId),
      orElse: () => history.isEmpty ? _none : history.first,
    );
    final lastIndex = days.indexWhere((d) => d.id == lastWithDay.dayId);
    final next = lastIndex < 0 ? days.first : days[(lastIndex + 1) % days.length];
    final lastOfNext = history.where((s) => s.dayId == next.id).firstOrNull;
    final others = days.where((d) => d.id != next.id).toList();

    final names = next.exercises.map((e) => e.exercise.name).toList();
    final preview = names.length <= 3
        ? names.join(', ')
        : '${names.take(3).join(', ')} +${names.length - 3}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCard(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('NEXT UP', style: AppText.label(c)),
              const SizedBox(height: Space.md),
              Text(next.name, style: AppText.display(c).copyWith(fontSize: 40)),
              const SizedBox(height: Space.sm),
              Text(
                names.isEmpty ? 'No exercises on this day yet' : preview,
                style: AppText.muted(c),
              ),
              if (lastOfNext != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Last time ${Fmt.ago(lastOfNext.startedAt)}  ·  '
                  '${Fmt.volume(lastOfNext.volume)} lifted',
                  style: TextStyle(fontSize: 13, color: c.inkFaint),
                ),
              ],
              const SizedBox(height: Space.xl),
              PrimaryButton(
                label: 'Start ${next.name}',
                icon: Icons.play_arrow_rounded,
                onPressed: next.exercises.isEmpty
                    ? null
                    : () => _start(context, next),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final d in others) ...[
                _Chip(
                  label: d.name,
                  onTap: d.exercises.isEmpty ? null : () => _start(context, d),
                ),
                const SizedBox(width: Space.sm),
              ],
              _Chip(
                label: 'Empty session',
                icon: Icons.add,
                onTap: () => _startEmpty(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static final _none = SessionSummary(
    id: '',
    dayId: null,
    title: '',
    startedAt: DateTime(2000),
    finishedAt: null,
    exerciseCount: 0,
    setCount: 0,
    volume: 0,
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.onTap, this.icon});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: c.line, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: c.inkMuted),
              const SizedBox(width: 4),
            ],
            Text(
              icon == null ? 'Start $label' : label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: onTap == null ? c.inkFaint : c.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mon–Sun with the days you trained filled in.
class _ThisWeek extends StatelessWidget {
  const _ThisWeek({required this.history});

  final List<SessionSummary> history;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final trained = <int>{
      for (final s in history)
        if (!s.startedAt.isBefore(monday)) s.startedAt.weekday,
    };
    final lastWeekStart = monday.subtract(const Duration(days: 7));
    final lastWeek = history
        .where(
          (s) => !s.startedAt.isBefore(lastWeekStart) && s.startedAt.isBefore(monday),
        )
        .length;
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          'This week',
          trailing: Text(
            '${trained.length} session${trained.length == 1 ? '' : 's'}'
            '${lastWeek > 0 ? '  ·  $lastWeek last week' : ''}',
            style: TextStyle(fontSize: 12.5, color: c.inkMuted),
          ),
        ),
        Row(
          children: [
            for (var d = 1; d <= 7; d++) ...[
              if (d > 1) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      height: 34,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: trained.contains(d) ? c.ink : c.surface,
                        borderRadius: BorderRadius.circular(Radii.sm),
                        border: d == now.weekday && !trained.contains(d)
                            ? Border.all(color: c.inkFaint, width: 1.2)
                            : null,
                      ),
                      child: trained.contains(d)
                          ? Icon(Icons.check_rounded, size: 18, color: c.page)
                          : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      letters[d - 1],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: d == now.weekday ? FontWeight.w700 : FontWeight.w500,
                        color: d == now.weekday ? c.ink : c.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.summary});

  final SessionSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = summary.duration;
    return Pressable(
      onTap: () => context.push('/report/${summary.id}'),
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
                  Text(summary.title, style: AppText.body(c).copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    '${Fmt.day(summary.startedAt)}'
                    '${d == null ? '' : '  ·  ${Fmt.duration(d)}'}'
                    '  ·  ${summary.setCount} sets',
                    style: TextStyle(fontSize: 13, color: c.inkMuted),
                  ),
                ],
              ),
            ),
            Text(
              Fmt.volume(summary.volume),
              style: AppText.number(c, size: 16).copyWith(color: c.inkMuted),
            ),
            const SizedBox(width: Space.xs),
            Icon(Icons.chevron_right, size: 20, color: c.inkFaint),
          ],
        ),
      ),
    );
  }
}
