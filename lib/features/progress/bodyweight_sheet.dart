import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/body_repository.dart';
import '../../domain/models.dart';

/// Log today's weight and see the trend.
class BodyweightSheet extends StatefulWidget {
  const BodyweightSheet({super.key});

  static Future<void> open(BuildContext context) =>
      showAppSheet<void>(context, builder: (_) => const BodyweightSheet());

  @override
  State<BodyweightSheet> createState() => _BodyweightSheetState();
}

class _BodyweightSheetState extends State<BodyweightSheet> {
  final _controller = TextEditingController();
  bool _prefilled = false;

  BodyRepository get _repo => sl<BodyRepository>();

  double? get _value =>
      double.tryParse(_controller.text.replaceAll(',', '.').trim());

  void _step(double d) {
    final v = (_value ?? 0) + d;
    _controller.text = Fmt.weight(double.parse(v.toStringAsFixed(1)));
    HapticFeedback.selectionClick();
    setState(() {});
  }

  Future<void> _save() async {
    final v = _value;
    if (v == null || v < 20 || v > 400) return;
    await _repo.log(DateTime.now(), v);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Logged ${Fmt.kg(v)} for today')),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: StreamBuilder<List<BodyweightEntry>>(
        stream: _repo.watchEntries(),
        builder: (context, snap) {
          final entries = snap.data ?? const <BodyweightEntry>[];
          if (!_prefilled && snap.hasData) {
            _prefilled = true;
            if (entries.isNotEmpty) {
              _controller.text = Fmt.weight(entries.last.weight);
            }
          }
          final valid = (_value ?? 0) >= 20 && (_value ?? 0) <= 400;
          return ListView(
            children: [
              Text('Bodyweight', style: AppText.heading(c)),
              const SizedBox(height: 2),
              Text(
                'Weigh in the same way each time — morning, before eating — '
                'and the trend means something.',
                style: AppText.muted(c),
              ),
              const SizedBox(height: Space.xl),
              Row(
                children: [
                  _Round(icon: Icons.remove_rounded, onTap: () => _step(-0.1)),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        LengthLimitingTextInputFormatter(5),
                      ],
                      onChanged: (_) => setState(() {}),
                      style: AppText.display(c),
                      decoration: const InputDecoration(
                        hintText: '0.0',
                        filled: false,
                        border: InputBorder.none,
                        suffixText: 'kg',
                      ),
                    ),
                  ),
                  _Round(icon: Icons.add_rounded, onTap: () => _step(0.1)),
                ],
              ),
              const SizedBox(height: Space.lg),
              PrimaryButton(label: 'Log today', onPressed: valid ? _save : null),
              const SizedBox(height: Space.xl),
              if (entries.length >= 2) ...[
                const SectionLabel('Trend'),
                TrendChart(
                  points: [for (final e in entries) (date: e.date, value: e.weight)],
                  format: (v) => v.toStringAsFixed(v >= 100 ? 0 : 1),
                  height: 180,
                ),
                const SizedBox(height: Space.xl),
              ],
              if (entries.isNotEmpty) ...[
                const SectionLabel('Weigh-ins'),
                for (final e in entries.reversed.take(30))
                  Dismissible(
                    key: ValueKey(e.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: Space.lg),
                      color: c.surfaceRaised,
                      child: Icon(Icons.delete_outline, color: c.danger),
                    ),
                    onDismissed: (_) => _repo.delete(e.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: Text(Fmt.day(e.date), style: AppText.body(c))),
                          Text(Fmt.kg(e.weight), style: AppText.number(c, size: 17)),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: Space.sm),
                Text(
                  'Swipe left to delete a weigh-in.',
                  style: TextStyle(fontSize: 12, color: c.inkFaint),
                ),
              ],
            ],
          );
        },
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
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
        child: Icon(icon, color: c.ink),
      ),
    );
  }
}
