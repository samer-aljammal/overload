import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/food_repository.dart';
import '../../data/photo_estimator.dart';
import 'photo_sheets.dart';
import '../../data/settings_repository.dart';
import '../../domain/nutrition.dart';
import 'food_sheets.dart';

/// Today's eating against your targets. Protein leads: for someone
/// training to get stronger, it's the number that matters most.
class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  DateTime _day = FoodRepository.dayOf(DateTime.now());
  final _repo = sl<FoodRepository>();

  bool get _isToday => _day == FoodRepository.dayOf(DateTime.now());

  void _shift(int days) {
    final next = _day.add(Duration(days: days));
    if (next.isAfter(FoodRepository.dayOf(DateTime.now()))) return;
    setState(() => _day = next);
  }

  // The new row and the moving totals are the confirmation; a snackbar
  // would only cover the button you tap next.
  Future<void> _add() => AddFoodSheet.show(context, _day);

  /// Name of the meal just saved; shown in place of the link for a few
  /// seconds so the save is visible (meals then live under Add food).
  String? _justSaved;

  Future<void> _saveMeal(List<FoodEntry> entries) async {
    final name = await SaveMealSheet.show(context, entries);
    if (name == null || !mounted) return;
    setState(() => _justSaved = name);
    await Future<void>.delayed(const Duration(seconds: 4));
    if (mounted && _justSaved == name) setState(() => _justSaved = null);
  }

  /// The day in order, with each meal's foods pulled together into one
  /// block where its first food was logged: a [FoodEntry] or a
  /// (name, entries) meal.
  static List<Object> _blocks(List<FoodEntry> entries) {
    final meals = <String, List<FoodEntry>>{};
    final out = <Object>[];
    for (final e in entries) {
      final name = e.meal;
      if (name == null) {
        out.add(e);
      } else if (meals.containsKey(name)) {
        meals[name]!.add(e);
      } else {
        meals[name] = [e];
        out.add(name);
      }
    }
    return [for (final b in out) b is String ? (b, meals[b]!) : b];
  }

  Future<void> _edit(FoodEntry e) async {
    final grams = await PortionSheet.show(
      context,
      food: Food(
        ref: e.foodRef ?? 'n:${e.name}',
        name: e.name,
        per100g: e.per100g,
        estimate: e.estimate,
      ),
      initialGrams: e.grams,
      onDelete: () => _repo.deleteEntry(e.id),
    );
    if (grams != null) await _repo.updateGrams(e, grams);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settings = sl<SettingsRepository>();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<List<FoodEntry>>(
          stream: _repo.watchDay(_day),
          builder: (context, snap) {
            final entries = snap.data ?? const <FoodEntry>[];
            final total = Macros.sum(entries.map((e) => e.macros));
            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 120),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isToday ? 'TODAY' : Fmt.day(_day).toUpperCase(),
                            style: AppText.label(c),
                          ),
                          const SizedBox(height: 4),
                          Text('Food', style: AppText.title(c)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous day',
                      onPressed: () => _shift(-1),
                      icon: Icon(Icons.chevron_left, color: c.inkMuted),
                    ),
                    IconButton(
                      tooltip: 'Next day',
                      onPressed: _isToday ? null : () => _shift(1),
                      icon: Icon(Icons.chevron_right, color: _isToday ? c.inkFaint : c.inkMuted),
                    ),
                  ],
                ),
                const SizedBox(height: Space.lg),
                ListenableBuilder(
                  listenable: settings,
                  builder: (context, _) => Reveal(
                    child: _Summary(
                      total: total,
                      proteinTarget: settings.proteinTarget,
                      calorieTarget: settings.calorieTarget,
                    ),
                  ),
                ),
                const SizedBox(height: Space.xl),
                if (entries.isEmpty)
                  EmptyState(
                    icon: Icons.restaurant_outlined,
                    title: _isToday ? 'Nothing logged yet today' : 'Nothing logged',
                    message: 'Search a food and set the grams. Save meals you '
                        'eat often to log them with one tap.',
                  )
                else ...[
                  SectionLabel(
                    '${entries.length} item${entries.length == 1 ? '' : 's'}',
                    trailing: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: _justSaved != null
                          ? Row(
                              key: const ValueKey('saved'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_rounded, size: 16, color: c.accent),
                                const SizedBox(width: 4),
                                Text(
                                  'Saved · reuse it from Add food',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          : TextButton(
                              key: const ValueKey('save'),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 24),
                                foregroundColor: c.inkMuted,
                              ),
                              onPressed: () => _saveMeal(entries),
                              child: const Text('Save as meal', style: TextStyle(fontSize: 13)),
                            ),
                    ),
                  ),
                  for (final (i, block) in _blocks(entries).indexed)
                    Reveal(
                      index: i,
                      child: switch (block) {
                        final FoodEntry e => _EntryRow(entry: e, onTap: () => _edit(e)),
                        final (String, List<FoodEntry>) meal => _MealCard(
                          name: meal.$1,
                          entries: meal.$2,
                          onTapEntry: _edit,
                          onUngroup: () => _repo.ungroupMeal(_day, meal.$1),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                ],
                const SizedBox(height: Space.xl),
                _WeekLine(until: _day),
              ],
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Row(
          children: [
            Expanded(
              child: PrimaryButton(label: 'Add food', icon: Icons.add, onPressed: _add),
            ),
            if (sl<PhotoEstimator>().available) ...[
              const SizedBox(width: Space.sm),
              Semantics(
                button: true,
                label: 'Log from a photo',
                child: Pressable(
                  onTap: () => logFromPhoto(context, _day),
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: c.ink,
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Icon(Icons.photo_camera_outlined, color: c.page),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.total,
    required this.proteinTarget,
    required this.calorieTarget,
  });

  final Macros total;
  final int? proteinTarget;
  final int? calorieTarget;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final noTargets = proteinTarget == null && calorieTarget == null;
    return AppCard(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TargetRow(
            label: 'PROTEIN',
            value: total.protein,
            unit: 'g',
            target: proteinTarget?.toDouble(),
            big: true,
          ),
          const SizedBox(height: Space.lg),
          _TargetRow(
            label: 'CALORIES',
            value: total.kcal,
            unit: 'kcal',
            target: calorieTarget?.toDouble(),
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Text(
                'Carbs ${total.carbs.round()} g',
                style: TextStyle(fontSize: 13.5, color: c.inkMuted),
              ),
              const SizedBox(width: Space.lg),
              Text(
                'Fat ${total.fat.round()} g',
                style: TextStyle(fontSize: 13.5, color: c.inkMuted),
              ),
              const Spacer(),
              if (noTargets)
                Pressable(
                  onTap: () => context.push('/settings'),
                  child: Text(
                    'Set targets',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: c.accent,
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

/// "142 / 160 g" with a thin bar. Orange once the target is reached —
/// the one place on this screen where reaching a number is progress.
class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required this.label,
    required this.value,
    required this.unit,
    required this.target,
    this.big = false,
  });

  final String label;
  final double value;
  final String unit;
  final double? target;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = target;
    final reached = t != null && value >= t;
    final left = t == null ? null : t - value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(label, style: AppText.label(c)),
            const Spacer(),
            if (left != null)
              Text(
                reached ? 'Target reached' : '${Fmt.kcal(left)} $unit to go',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: reached ? FontWeight.w600 : FontWeight.w500,
                  color: reached ? c.accent : c.inkMuted,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            AnimatedNumber(
              value: value,
              format: (v) => Fmt.kcal(v),
              style: AppText.number(c, size: big ? 40 : 26),
            ),
            const SizedBox(width: 6),
            Text(
              t == null ? unit : '/ ${Fmt.kcal(t)} $unit',
              style: TextStyle(fontSize: 14, color: c.inkMuted),
            ),
          ],
        ),
        if (t != null && t > 0) ...[
          const SizedBox(height: Space.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(
              children: [
                Container(height: 6, color: c.surfaceRaised),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: (value / t).clamp(0, 1).toDouble()),
                  duration: const Duration(milliseconds: 500),
                  curve: const Cubic(0.2, 0.0, 0.0, 1.0),
                  builder: (context, f, _) => FractionallySizedBox(
                    widthFactor: f,
                    child: Container(height: 6, color: reached ? c.accent : c.ink),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.onTap, this.last = false});

  final FoodEntry entry;
  final VoidCallback onTap;

  /// Inside a meal card the last row has no divider under it.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = entry.macros;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.name,
                          style: AppText.body(c).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (entry.estimate) ...[
                        const SizedBox(width: 6),
                        const Tag('est.'),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${Fmt.weight(double.parse(entry.grams.toStringAsFixed(1)))} g  ·  '
                    '${m.protein.round()} g protein',
                    style: TextStyle(fontSize: 13, color: c.inkMuted),
                  ),
                ],
              ),
            ),
            Text(
              Fmt.kcal(m.kcal),
              style: AppText.number(c, size: 17).copyWith(color: c.inkMuted),
            ),
            Text(' kcal', style: TextStyle(fontSize: 12, color: c.inkFaint)),
          ],
        ),
      ),
    );
  }
}

/// Foods eaten together, under the name they were saved as.
class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.name,
    required this.entries,
    required this.onTapEntry,
    required this.onUngroup,
  });

  final String name;
  final List<FoodEntry> entries;
  final ValueChanged<FoodEntry> onTapEntry;
  final VoidCallback onUngroup;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final total = Macros.sum(entries.map((e) => e.macros));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: AppText.heading(c)),
                      const SizedBox(height: 2),
                      Text(
                        '${Fmt.kcal(total.kcal)} kcal  ·  ${total.protein.round()} g protein  ·  '
                        '${entries.length} food${entries.length == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 13, color: c.inkMuted),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<void>(
                  tooltip: 'Meal options',
                  icon: Icon(Icons.more_horiz_rounded, color: c.inkMuted),
                  itemBuilder: (_) => [
                    PopupMenuItem(onTap: onUngroup, child: const Text('Ungroup')),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: Column(
                children: [
                  for (final (i, e) in entries.indexed)
                    _EntryRow(
                      entry: e,
                      onTap: () => onTapEntry(e),
                      last: i == entries.length - 1,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The last 7 days at a glance: how consistent the eating is, which
/// matters more than any single day.
class _WeekLine extends StatelessWidget {
  const _WeekLine({required this.until});

  final DateTime until;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return StreamBuilder<Map<DateTime, Macros>>(
      stream: sl<FoodRepository>().watchDailyTotals(until: until, days: 7),
      builder: (context, snap) {
        final days = snap.data?.values.toList() ?? const <Macros>[];
        if (days.length < 2) return const SizedBox.shrink();
        final protein = days.map((d) => d.protein).average;
        final kcal = days.map((d) => d.kcal).average;
        return Text(
          '7-day average (${days.length} days logged): ${protein.round()} g protein  ·  '
          '${Fmt.kcal(kcal)} kcal',
          style: TextStyle(fontSize: 13, color: c.inkMuted),
        );
      },
    );
  }
}
