import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../domain/progression.dart';

enum SetEditAction { log, save, unlog, delete }

class SetEditResult {
  const SetEditResult(this.action, {this.weight = 0, this.reps = 0});

  final SetEditAction action;
  final double weight;
  final int reps;
}

/// Big-target editor for one set. Built for a sweaty thumb between sets:
/// steppers for the usual one-notch change, the number itself is typeable
/// for anything bigger.
class SetEditorSheet extends StatefulWidget {
  const SetEditorSheet({
    super.key,
    required this.exerciseName,
    required this.setNumber,
    required this.weight,
    required this.reps,
    required this.previous,
    required this.done,
    required this.increment,
    required this.canDelete,
  });

  final String exerciseName;
  final int setNumber;
  final double weight;
  final int reps;
  final SetRecord? previous;
  final bool done;
  final double increment;
  final bool canDelete;

  static Future<SetEditResult?> show(
    BuildContext context, {
    required String exerciseName,
    required int setNumber,
    required double weight,
    required int reps,
    required SetRecord? previous,
    required bool done,
    required double increment,
    required bool canDelete,
  }) => showAppSheet<SetEditResult>(
    context,
    builder: (_) => SetEditorSheet(
      exerciseName: exerciseName,
      setNumber: setNumber,
      weight: weight,
      reps: reps,
      previous: previous,
      done: done,
      increment: increment,
      canDelete: canDelete,
    ),
  );

  @override
  State<SetEditorSheet> createState() => _SetEditorSheetState();
}

class _SetEditorSheetState extends State<SetEditorSheet> {
  late final _weight = TextEditingController(text: Fmt.weight(widget.weight));
  late final _reps = TextEditingController(
    text: widget.reps == 0 ? '' : '${widget.reps}',
  );

  double get _w =>
      double.tryParse(_weight.text.replaceAll(',', '.').trim()) ?? 0;
  int get _r => int.tryParse(_reps.text.trim()) ?? 0;

  void _stepWeight(int dir) {
    final next = (_w + dir * widget.increment).clamp(0, 999).toDouble();
    _weight.text = Fmt.weight(
      Progression.roundToIncrement(next, widget.increment / 2),
    );
    HapticFeedback.selectionClick();
    setState(() {});
  }

  void _stepReps(int dir) {
    final next = (_r + dir).clamp(0, 100);
    _reps.text = '$next';
    HapticFeedback.selectionClick();
    setState(() {});
  }

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prev = widget.previous;
    final current = SetRecord(_w, _r);
    final outcome = _r == 0 ? null : Progression.compare(current, prev);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.exerciseName} · Set ${widget.setNumber}',
          style: AppText.heading(c),
        ),
        const SizedBox(height: 2),
        Text(
          prev == null ? 'No previous set to beat' : 'Last time ${Fmt.set(prev)}',
          style: AppText.muted(c),
        ),
        const SizedBox(height: Space.xl),
        _Stepper(
          label: 'WEIGHT · KG',
          controller: _weight,
          decimal: true,
          hint: '0',
          onMinus: () => _stepWeight(-1),
          onPlus: () => _stepWeight(1),
          onChanged: () => setState(() {}),
          footnote: _w == 0 ? 'Leave at 0 for bodyweight' : null,
        ),
        const SizedBox(height: Space.lg),
        _Stepper(
          label: 'REPS',
          controller: _reps,
          decimal: false,
          hint: '0',
          autofocus: widget.reps == 0 && widget.weight > 0,
          onMinus: () => _stepReps(-1),
          onPlus: () => _stepReps(1),
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: Space.lg),
        SizedBox(
          height: 22,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: outcome == null
                ? const SizedBox.shrink()
                : Row(
                    key: ValueKey(outcome),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutcomeMark(outcome, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        _outcomeText(outcome, current, prev),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: outcome == SetOutcome.beat ? c.accent : c.inkMuted,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: Space.lg),
        PrimaryButton(
          label: widget.done ? 'Save' : 'Log set',
          icon: widget.done ? null : Icons.check_rounded,
          onPressed: _r <= 0
              ? null
              : () => Navigator.pop(
                  context,
                  SetEditResult(
                    widget.done ? SetEditAction.save : SetEditAction.log,
                    weight: _w,
                    reps: _r,
                  ),
                ),
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            if (!widget.done)
              Expanded(
                child: TextButton(
                  onPressed: _r <= 0 && _w <= 0
                      ? null
                      : () => Navigator.pop(
                          context,
                          SetEditResult(SetEditAction.save, weight: _w, reps: _r),
                        ),
                  child: Text(
                    'Save without logging',
                    style: TextStyle(color: c.inkMuted),
                  ),
                ),
              ),
            if (widget.done)
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(
                    context,
                    const SetEditResult(SetEditAction.unlog),
                  ),
                  child: Text('Mark not done', style: TextStyle(color: c.inkMuted)),
                ),
              ),
            if (widget.canDelete)
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(
                    context,
                    const SetEditResult(SetEditAction.delete),
                  ),
                  child: Text('Delete set', style: TextStyle(color: c.danger)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _outcomeText(SetOutcome o, SetRecord now, SetRecord? prev) {
    switch (o) {
      case SetOutcome.beat:
        return 'Beats last time';
      case SetOutcome.matched:
        return 'Matches last time';
      case SetOutcome.fresh:
        return 'New set';
      case SetOutcome.below:
        if (prev != null && now.weight == prev.weight) {
          final short = prev.reps - now.reps;
          return '$short rep${short == 1 ? '' : 's'} short of last time';
        }
        return 'Below last time';
    }
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.controller,
    required this.decimal,
    required this.hint,
    required this.onMinus,
    required this.onPlus,
    required this.onChanged,
    this.footnote,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController controller;
  final bool decimal;
  final String hint;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onChanged;
  final String? footnote;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: AppText.label(c)),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            _RoundButton(icon: Icons.remove_rounded, onTap: onMinus),
            Expanded(
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
                  ),
                  LengthLimitingTextInputFormatter(decimal ? 6 : 3),
                ],
                onChanged: (_) => onChanged(),
                onTap: () => controller.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: controller.text.length,
                ),
                style: AppText.display(c),
                decoration: InputDecoration(
                  hintText: hint,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                ),
              ),
            ),
            _RoundButton(icon: Icons.add_rounded, onTap: onPlus),
          ],
        ),
        if (footnote != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(
              footnote!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: c.inkFaint),
            ),
          ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});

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
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: c.ink, size: 26),
      ),
    );
  }
}
