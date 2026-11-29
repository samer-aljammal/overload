import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import '../../data/program_setup.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../../domain/program_parser.dart';

/// Paste a program from a notes app; see exactly what will be created
/// before saving.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  ParsedProgram _parsed = const ParsedProgram(days: [], restDays: 0);
  bool _saving = false;

  void _onChanged() => setState(() => _parsed = ProgramParser.parse(_text.text));

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    _text.text = text;
    _onChanged();
  }

  Future<void> _save() async {
    final existing = await sl<TrainingRepository>().watchDays().first;
    if (!mounted) return;
    var replace = false;
    if (existing.isNotEmpty) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final c = ctx.colors;
          return AlertDialog(
            title: Text('You already have a program', style: AppText.heading(c)),
            content: Text(
              'Replace your ${existing.length} current day${existing.length == 1 ? '' : 's'} '
              'with these, or add these after them? Your past sessions are '
              'kept either way.',
              style: AppText.muted(c),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: TextStyle(color: c.inkMuted)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Add', style: TextStyle(color: c.ink)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Replace', style: TextStyle(color: c.accent)),
              ),
            ],
          );
        },
      );
      if (choice == null) return;
      replace = choice;
    }
    setState(() => _saving = true);
    await sl<ProgramSetup>().applyParsed(_parsed, replace: replace);
    await sl<SettingsRepository>().setOnboarded();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported ${_parsed.days.length} days, ${_parsed.exerciseCount} exercises',
        ),
      ),
    );
    context.go('/program');
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = _parsed;
    return Scaffold(
      appBar: AppBar(title: const Text('Import program')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, 120),
        children: [
          Text(
            'Paste your program the way you wrote it. Days like “Push” or '
            '“Day 1 — Push” and lines like “Bench press 3×5–8” or “Bench press '
            '3 5–8” are picked up; headings and notes are skipped.',
            style: AppText.muted(c),
          ),
          const SizedBox(height: Space.lg),
          Stack(
            children: [
              TextField(
                controller: _text,
                onChanged: (_) => _onChanged(),
                maxLines: 9,
                minLines: 9,
                style: TextStyle(fontSize: 13.5, height: 1.45, color: c.ink),
                decoration: const InputDecoration(
                  hintText: 'DAY 1 — PUSH\n1. Bench press — 4×4–6\n2. Incline press — 3×6–8\n\nDAY 2 — PULL\n…',
                ),
              ),
              if (_text.text.isEmpty)
                Positioned(
                  right: Space.sm,
                  bottom: Space.sm,
                  child: PrimaryButton(
                    label: 'Paste',
                    icon: Icons.content_paste_rounded,
                    expand: false,
                    onPressed: _paste,
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.xl),
          if (_text.text.trim().isNotEmpty && p.isEmpty)
            AppCard(
              color: c.surfaceRaised,
              child: Text(
                'No exercises found yet. Each one needs sets × reps on its line, '
                'like “Squat 3x5” or “Leg press — 3×8–12”.',
                style: AppText.muted(c),
              ),
            ),
          if (!p.isEmpty) ...[
            SectionLabel(
              'Preview',
              trailing: Text(
                '${p.days.length} days · ${p.exerciseCount} exercises'
                '${p.restDays > 0 ? ' · ${p.restDays} rest skipped' : ''}',
                style: TextStyle(fontSize: 12.5, color: c.inkMuted),
              ),
            ),
            for (final (i, d) in p.days.indexed) ...[
              _DayPreview(day: d, number: i + 1),
              const SizedBox(height: Space.sm),
            ],
            const SizedBox(height: Space.xs),
            Text(
              'Rest days aren’t needed: the app always suggests the day after '
              'the one you trained last, whenever that was.',
              style: TextStyle(fontSize: 12.5, color: c.inkFaint),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.md),
        child: PrimaryButton(
          label: p.isEmpty ? 'Import' : 'Import ${p.days.length} days',
          icon: Icons.download_done_rounded,
          onPressed: p.isEmpty || _saving ? null : _save,
        ),
      ),
    );
  }
}

class _DayPreview extends StatelessWidget {
  const _DayPreview({required this.day, required this.number});

  final ParsedDay day;
  final int number;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '$number',
                  style: AppText.number(c, size: 18).copyWith(color: c.inkFaint),
                ),
              ),
              Text(day.name, style: AppText.heading(c)),
            ],
          ),
          const SizedBox(height: Space.sm),
          for (final e in day.exercises)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(e.name, style: TextStyle(fontSize: 14, color: c.inkMuted)),
                  ),
                  Text(
                    '${e.sets} × ${e.repMin == e.repMax ? '${e.repMin}' : '${e.repMin}–${e.repMax}'}',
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
    );
  }
}
