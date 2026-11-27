import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/program_setup.dart';
import '../../data/templates.dart';
import '../../data/training_repository.dart';
import '../../domain/models.dart';

class ProgramScreen extends StatelessWidget {
  const ProgramScreen({super.key});

  Future<void> _addDay(BuildContext context) async {
    final name = await promptText(
      context,
      title: 'New day',
      hint: 'e.g. Push, Upper A, Day 3',
      action: 'Add',
    );
    if (name == null) return;
    final id = await sl<TrainingRepository>().addDay(name);
    if (context.mounted) await context.push('/day/$id');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final repo = sl<TrainingRepository>();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<List<ProgramDay>>(
          stream: repo.watchDays(),
          builder: (context, snap) {
            if (!snap.hasData) return const SizedBox.shrink();
            final days = snap.data!;
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.gutter,
                    Space.lg,
                    Space.gutter,
                    Space.lg,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('YOUR SPLIT', style: AppText.label(c)),
                        const SizedBox(height: 4),
                        Text('Program', style: AppText.title(c)),
                        const SizedBox(height: Space.sm),
                        Text(
                          days.isEmpty
                              ? 'Pick a starting split or build your own.'
                              : 'Days repeat in this order. Hold and drag to reorder.',
                          style: AppText.muted(c),
                        ),
                      ],
                    ),
                  ),
                ),
                if (days.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    sliver: SliverToBoxAdapter(
                      child: TemplateList(
                        onCustom: () => _addDay(context),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    sliver: SliverReorderableList(
                      itemCount: days.length,
                      onReorderItem: (from, to) {
                        final ids = days.map((d) => d.id).toList();
                        ids.insert(to, ids.removeAt(from));
                        repo.reorderDays(ids);
                      },
                      proxyDecorator: (child, _, _) =>
                          Material(color: Colors.transparent, child: child),
                      itemBuilder: (context, i) {
                        final d = days[i];
                        return ReorderableDelayedDragStartListener(
                          key: ValueKey(d.id),
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: Space.md),
                            child: Reveal(
                              index: i,
                              child: _DayCard(day: d, number: i + 1),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (days.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.gutter,
                      Space.xs,
                      Space.gutter,
                      Space.xxl,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: SecondaryButton(
                              label: 'Add day',
                              icon: Icons.add,
                              onPressed: () => _addDay(context),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: SecondaryButton(
                              label: 'Paste program',
                              icon: Icons.content_paste_rounded,
                              onPressed: () => context.push('/import'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.number});

  final ProgramDay day;
  final int number;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: () => context.push('/day/${day.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '$number',
              style: AppText.number(c, size: 20).copyWith(color: c.inkFaint),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day.name, style: AppText.heading(c)),
                const SizedBox(height: 4),
                if (day.exercises.isEmpty)
                  Text('No exercises yet', style: AppText.muted(c))
                else
                  for (final e in day.exercises)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.exercise.name,
                              style: TextStyle(fontSize: 14, color: c.inkMuted),
                            ),
                          ),
                          Text(
                            '${e.sets} × ${e.rangeLabel}',
                            style: TextStyle(
                              fontSize: 13,
                              color: c.inkFaint,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Icon(Icons.chevron_right, color: c.inkFaint),
        ],
      ),
    );
  }
}

/// The starting-split choices, shared by onboarding and an empty program.
class TemplateList extends StatelessWidget {
  const TemplateList({super.key, required this.onCustom, this.onApplied});

  final VoidCallback onCustom;
  final VoidCallback? onApplied;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        AppCard(
          onTap: () => context.push('/import'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Paste my program', style: AppText.heading(c)),
                    const SizedBox(height: 2),
                    Text(
                      'Already have it written in your notes? Paste it and '
                      'every day and exercise is set up for you.',
                      style: AppText.muted(c),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Icon(Icons.content_paste_rounded, color: c.accent),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        for (final t in programTemplates) ...[
          AppCard(
            onTap: () async {
              await sl<ProgramSetup>().applyTemplate(t);
              onApplied?.call();
            },
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: AppText.heading(c)),
                      const SizedBox(height: 2),
                      Text(t.description, style: AppText.muted(c)),
                      const SizedBox(height: Space.sm),
                      Text(
                        t.days.map((d) => d.name).join('  ·  '),
                        style: TextStyle(fontSize: 13, color: c.inkFaint),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.add_circle_outline, color: c.accent),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
        ],
        AppCard(
          onTap: onCustom,
          color: Colors.transparent,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Build my own', style: AppText.heading(c)),
                    const SizedBox(height: 2),
                    Text(
                      'Start with an empty day and add your exercises.',
                      style: AppText.muted(c),
                    ),
                  ],
                ),
              ),
              Icon(Icons.edit_outlined, color: c.inkMuted),
            ],
          ),
        ),
      ],
    );
  }
}
