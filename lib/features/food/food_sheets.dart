import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/food_repository.dart';
import '../../domain/nutrition.dart';

/// "1,840 kcal · 142 P · 210 C · 55 F" in one compact line.
String macroLine(Macros m) =>
    '${Fmt.kcal(m.kcal)} kcal  ·  ${m.protein.round()} P  ·  '
    '${m.carbs.round()} C  ·  ${m.fat.round()} F';

/// Search foods (recent and saved meals when empty) and log one.
/// Returns true when something was logged.
class AddFoodSheet extends StatefulWidget {
  const AddFoodSheet({super.key, required this.day});

  final DateTime day;

  static Future<bool?> show(BuildContext context, DateTime day) =>
      showAppSheet<bool>(context, builder: (_) => AddFoodSheet(day: day));

  @override
  State<AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends State<AddFoodSheet> {
  final _query = TextEditingController();
  final _repo = sl<FoodRepository>();
  late final Future<List<FoodEntry>> _recent = _repo.recent();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _pick(Food food) async {
    final grams = await PortionSheet.show(context, food: food);
    if (grams == null) return;
    await _repo.logFood(food, grams, widget.day);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _create() async {
    final food = await CreateFoodSheet.show(context, name: _query.text.trim());
    if (food != null) await _pick(food);
  }

  Future<void> _logMeal(SavedMeal meal) async {
    await _repo.logMeal(meal, widget.day);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add food', style: AppText.heading(c)),
          const SizedBox(height: Space.md),
          TextField(
            controller: _query,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Search: chicken, rice, eggs, hummus…',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Space.sm),
          Expanded(
            child: _query.text.trim().isEmpty ? _emptyState(c) : _results(c),
          ),
        ],
      ),
    );
  }

  Widget _results(AppColors c) {
    return StreamBuilder<List<Food>>(
      stream: _repo.watchAllFoods(),
      builder: (context, snap) {
        final hits = FoodSearch.search(snap.data ?? const [], _query.text);
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            for (final f in hits) _FoodTile(food: f, onTap: () => _pick(f)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.add_circle_outline, color: c.accent),
              title: Text(
                hits.isEmpty
                    ? 'Not found — create “${_query.text.trim()}”'
                    : 'Create “${_query.text.trim()}”',
                style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Type the values from the package label',
                style: TextStyle(fontSize: 12.5, color: c.inkFaint),
              ),
              onTap: _create,
            ),
          ],
        );
      },
    );
  }

  Widget _emptyState(AppColors c) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        StreamBuilder<List<SavedMeal>>(
          stream: _repo.watchMeals(),
          builder: (context, snap) {
            final meals = snap.data ?? const <SavedMeal>[];
            if (meals.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Space.sm),
                const SectionLabel('Saved meals · one tap logs all'),
                for (final m in meals)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(m.name, style: AppText.body(c).copyWith(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      macroLine(m.macros),
                      style: TextStyle(fontSize: 12.5, color: c.inkMuted),
                    ),
                    trailing: Icon(Icons.add_circle, color: c.accent),
                    onTap: () => _logMeal(m),
                  ),
              ],
            );
          },
        ),
        FutureBuilder<List<FoodEntry>>(
          future: _recent,
          builder: (context, snap) {
            final recent = snap.data ?? const <FoodEntry>[];
            if (recent.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: Space.xl),
                child: Text(
                  'Search the built-in list of about 120 foods, including '
                  'Syrian dishes. Anything missing, create it once from the label.',
                  textAlign: TextAlign.center,
                  style: AppText.muted(c),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Space.sm),
                const SectionLabel('Recent'),
                for (final e in recent)
                  _FoodTile(
                    food: Food(
                      ref: e.foodRef ?? 'n:${e.name}',
                      name: e.name,
                      per100g: e.per100g,
                      servingGrams: e.grams,
                      servingName: 'last time',
                      estimate: e.estimate,
                    ),
                    onTap: () => _pick(
                      Food(
                        ref: e.foodRef ?? 'n:${e.name}',
                        name: e.name,
                        per100g: e.per100g,
                        servingGrams: e.grams,
                        servingName: 'last time',
                        estimate: e.estimate,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.food, required this.onTap});

  final Food food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = food.per100g;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Row(
        children: [
          Flexible(child: Text(food.name, style: AppText.body(c))),
          if (food.estimate) ...[
            const SizedBox(width: 6),
            const Tag('est.'),
          ],
          if (food.custom) ...[
            const SizedBox(width: 6),
            const Tag('mine'),
          ],
        ],
      ),
      subtitle: Text(
        '${p.kcal.round()} kcal · ${_g(p.protein)} P per 100 g',
        style: TextStyle(fontSize: 12.5, color: c.inkMuted),
      ),
      trailing: Icon(Icons.chevron_right, color: c.inkFaint),
      onTap: onTap,
    );
  }
}

String _g(double v) => v >= 10 ? v.round().toString() : v.toStringAsFixed(1);

/// Choose how much. Returns grams, or null. With [onDelete], it edits an
/// existing entry instead.
class PortionSheet extends StatefulWidget {
  const PortionSheet({
    super.key,
    required this.food,
    this.initialGrams,
    this.onDelete,
  });

  final Food food;
  final double? initialGrams;
  final VoidCallback? onDelete;

  static Future<double?> show(
    BuildContext context, {
    required Food food,
    double? initialGrams,
    VoidCallback? onDelete,
  }) => showAppSheet<double>(
    context,
    builder: (_) => PortionSheet(
      food: food,
      initialGrams: initialGrams,
      onDelete: onDelete,
    ),
  );

  @override
  State<PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<PortionSheet> {
  late final _grams = TextEditingController(
    text: _fmt(widget.initialGrams ?? widget.food.defaultGrams),
  );

  static String _fmt(double g) =>
      g == g.roundToDouble() ? g.toStringAsFixed(0) : g.toStringAsFixed(1);

  double get _g => double.tryParse(_grams.text.replaceAll(',', '.')) ?? 0;

  void _set(double g) {
    _grams.text = _fmt(g.clamp(0, 5000).toDouble());
    HapticFeedback.selectionClick();
    setState(() {});
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = widget.food;
    final m = f.per100g.forGrams(_g);
    final serving = f.servingGrams;
    final step = _g < 50 ? 5.0 : 10.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(f.name, style: AppText.heading(c)),
        if (f.estimate)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Estimate for a typical recipe — home-cooked dishes vary.',
              style: TextStyle(fontSize: 12.5, color: c.inkFaint),
            ),
          ),
        const SizedBox(height: Space.xl),
        Text('AMOUNT · GRAMS', style: AppText.label(c)),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            _Round(icon: Icons.remove_rounded, onTap: () => _set(_g - step)),
            Expanded(
              child: TextField(
                controller: _grams,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                onChanged: (_) => setState(() {}),
                onTap: () => _grams.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _grams.text.length,
                ),
                style: AppText.display(c),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
            _Round(icon: Icons.add_rounded, onTap: () => _set(_g + step)),
          ],
        ),
        if (serving != null) ...[
          const SizedBox(height: Space.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final n in f.servingName == 'last time' ? [1.0] : [0.5, 1.0, 2.0, 3.0])
                _Chip(
                  label: f.servingName == 'last time'
                      ? 'Same as last time (${_fmt(serving)} g)'
                      : '${n == 0.5 ? '½' : _fmt(n)} ${f.servingName ?? 'serving'} · ${_fmt(serving * n)} g',
                  selected: (_g - serving * n).abs() < 0.01,
                  onTap: () => _set(serving * n),
                ),
            ],
          ),
        ],
        const SizedBox(height: Space.xl),
        Row(
          children: [
            _Stat(label: 'kcal', value: m.kcal.round().toString(), strong: true),
            _Stat(label: 'protein', value: '${_g1(m.protein)} g', strong: true),
            _Stat(label: 'carbs', value: '${_g1(m.carbs)} g'),
            _Stat(label: 'fat', value: '${_g1(m.fat)} g'),
          ],
        ),
        const SizedBox(height: Space.xl),
        PrimaryButton(
          label: widget.onDelete == null ? 'Log' : 'Save',
          icon: widget.onDelete == null ? Icons.check_rounded : null,
          onPressed: _g <= 0 ? null : () => Navigator.pop(context, _g),
        ),
        if (widget.onDelete != null) ...[
          const SizedBox(height: Space.sm),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onDelete!();
            },
            child: Text('Remove from log', style: TextStyle(color: c.danger)),
          ),
        ],
      ],
    );
  }

  static String _g1(double v) => v >= 10 ? v.round().toString() : v.toStringAsFixed(1);
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: AppText.number(c, size: strong ? 22 : 18).copyWith(
              color: strong ? c.ink : c.inkMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12, color: c.inkFaint)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: false,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.ink : c.surfaceRaised,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? c.page : c.ink,
          ),
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: false,
      scale: 0.9,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
        child: Icon(icon, color: c.ink, size: 26),
      ),
    );
  }
}

/// A food of your own, typed from a package label (per 100 g).
class CreateFoodSheet extends StatefulWidget {
  const CreateFoodSheet({super.key, this.name = ''});

  final String name;

  static Future<Food?> show(BuildContext context, {String name = ''}) =>
      showAppSheet<Food>(context, builder: (_) => CreateFoodSheet(name: name));

  @override
  State<CreateFoodSheet> createState() => _CreateFoodSheetState();
}

class _CreateFoodSheetState extends State<CreateFoodSheet> {
  late final _name = TextEditingController(text: widget.name);
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();
  final _serving = TextEditingController();
  final _servingName = TextEditingController();

  double? _n(TextEditingController t) =>
      double.tryParse(t.text.replaceAll(',', '.').trim());

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _n(_kcal) != null &&
      _n(_protein) != null &&
      _n(_carbs) != null &&
      _n(_fat) != null;

  @override
  void dispose() {
    for (final t in [_name, _kcal, _protein, _carbs, _fat, _serving, _servingName]) {
      t.dispose();
    }
    super.dispose();
  }

  Widget _field(TextEditingController t, String label, {bool number = true}) =>
      TextField(
        controller: t,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New food', style: AppText.heading(c)),
          const SizedBox(height: 2),
          Text(
            'Copy the “per 100 g” column from the nutrition label.',
            style: AppText.muted(c),
          ),
          const SizedBox(height: Space.lg),
          _field(_name, 'Name', number: false),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(child: _field(_kcal, 'kcal')),
              const SizedBox(width: Space.sm),
              Expanded(child: _field(_protein, 'Protein g')),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(child: _field(_carbs, 'Carbs g')),
              const SizedBox(width: Space.sm),
              Expanded(child: _field(_fat, 'Fat g')),
            ],
          ),
          const SizedBox(height: Space.lg),
          Text('OPTIONAL · ONE PORTION', style: AppText.label(c)),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(child: _field(_serving, 'Grams')),
              const SizedBox(width: Space.sm),
              Expanded(child: _field(_servingName, 'Called (bar, cup…)', number: false)),
            ],
          ),
          const SizedBox(height: Space.xl),
          PrimaryButton(
            label: 'Save food',
            onPressed: !_valid
                ? null
                : () async {
                    final food = await sl<FoodRepository>().createFood(
                      name: _name.text,
                      per100g: Macros(
                        kcal: _n(_kcal)!,
                        protein: _n(_protein)!,
                        carbs: _n(_carbs)!,
                        fat: _n(_fat)!,
                      ),
                      servingGrams: _n(_serving),
                      servingName: _servingName.text.trim().isEmpty
                          ? null
                          : _servingName.text.trim(),
                    );
                    if (context.mounted) Navigator.pop(context, food);
                  },
          ),
        ],
      ),
    );
  }
}

/// Pick entries from a day and save them as a one-tap meal.
class SaveMealSheet extends StatefulWidget {
  const SaveMealSheet({super.key, required this.entries});

  final List<FoodEntry> entries;

  /// Returns the saved meal's name, or null if cancelled.
  static Future<String?> show(BuildContext context, List<FoodEntry> entries) =>
      showAppSheet<String>(context, builder: (_) => SaveMealSheet(entries: entries));

  @override
  State<SaveMealSheet> createState() => _SaveMealSheetState();
}

class _SaveMealSheetState extends State<SaveMealSheet> {
  final _name = TextEditingController();
  // Foods not yet in a meal card; if every food already is, all of them.
  late final Set<String> _picked = () {
    final loose = widget.entries.where((e) => e.meal == null);
    return (loose.isEmpty ? widget.entries : loose).map((e) => e.id).toSet();
  }();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Save as a meal', style: AppText.heading(c)),
          const SizedBox(height: 2),
          Text(
            'The foods you pick become one card on your day. Next time, log '
            'it all with one tap from Add food.',
            style: AppText.muted(c),
          ),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Name, e.g. My breakfast'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Space.sm),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final e in widget.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _picked.contains(e.id),
                    activeColor: c.ink,
                    checkColor: c.page,
                    onChanged: (v) => setState(
                      () => v == true ? _picked.add(e.id) : _picked.remove(e.id),
                    ),
                    title: Text(e.name, style: AppText.body(c)),
                    subtitle: Text(
                      '${e.grams.round()} g · ${e.macros.kcal.round()} kcal',
                      style: TextStyle(fontSize: 12.5, color: c.inkMuted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          PrimaryButton(
            label: 'Save meal',
            onPressed: _name.text.trim().isEmpty || _picked.isEmpty
                ? null
                : () async {
                    final repo = sl<FoodRepository>();
                    await repo.groupAsMeal(_picked, _name.text);
                    await repo.saveMeal(_name.text, [
                      for (final e in widget.entries)
                        if (_picked.contains(e.id))
                          SavedMealItem(
                            name: e.name,
                            foodRef: e.foodRef,
                            grams: e.grams,
                            per100g: e.per100g,
                            estimate: e.estimate,
                          ),
                    ]);
                    if (context.mounted) Navigator.pop(context, _name.text.trim());
                  },
          ),
        ],
      ),
    );
  }
}
