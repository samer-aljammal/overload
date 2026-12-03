import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/backup_service.dart';
import '../../data/body_repository.dart';
import '../../data/photo_estimator.dart';
import '../../domain/models.dart';
import '../../domain/nutrition.dart';
import '../../data/program_setup.dart';
import '../../data/settings_repository.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _increments = [1.0, 1.25, 2.5, 5.0];

  void _toast(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _export(BuildContext context) async {
    try {
      final json = await sl<BackupService>().export();
      final name = 'overload-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.json';
      // From memory, not a temp file, so the same code works in the
      // browser: on iPhone it opens the share sheet ("Save to Files").
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(json)),
              name: name,
              mimeType: 'application/json',
            ),
          ],
          fileNameOverrides: [name],
          subject: 'Overload backup',
        ),
      );
    } on Exception catch (e) {
      if (context.mounted) _toast(context, 'Export failed: $e');
    }
  }

  Future<void> _import(BuildContext context) async {
    // No type filter: a backup saved to Drive often comes back as a
    // generic file type, and the import validates the content anyway.
    final picked = await openFile();
    if (picked == null || !context.mounted) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    final ok = await confirm(
      context,
      title: 'Restore this backup?',
      message: 'Everything on this phone is replaced by the backup.',
      action: 'Restore',
      destructive: true,
    );
    if (!ok) return;
    try {
      await sl<BackupService>().import(utf8.decode(bytes));
      if (context.mounted) _toast(context, 'Backup restored');
    } on FormatException catch (e) {
      if (context.mounted) _toast(context, e.message);
    }
  }

  Future<void> _erase(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Erase everything?',
      message:
          'Your program, every session and every weigh-in are deleted. '
          'Export a backup first if you might want them back.',
      action: 'Erase',
      destructive: true,
    );
    if (!ok) return;
    await sl<BackupService>().wipe();
    if (context.mounted) context.go('/program');
  }

  Future<void> _sample(BuildContext context) async {
    if (!await sl<BackupService>().isEmpty()) {
      if (context.mounted) {
        _toast(context, 'Sample data only loads into an empty app. Erase first.');
      }
      return;
    }
    await sl<ProgramSetup>().seedSampleData();
    if (context.mounted) context.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final settings = sl<SettingsRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
          children: [
            const SectionLabel('Appearance'),
            _Choice(
              labels: const ['System', 'Light', 'Dark'],
              icons: const [
                Icons.brightness_auto_outlined,
                Icons.light_mode_outlined,
                Icons.dark_mode_outlined,
              ],
              selected: settings.themeMode.index,
              onChanged: (i) => settings.setThemeMode(ThemeMode.values[i]),
            ),
            const SizedBox(height: Space.xl),
            const SectionLabel('Daily targets'),
            const _Targets(),
            if (sl<PhotoEstimator>().available) ...[
              const SizedBox(height: Space.xl),
              const SectionLabel('Photo estimates'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      initialValue: settings.inviteCode,
                      decoration: const InputDecoration(labelText: 'Invite code'),
                      onChanged: settings.setInviteCode,
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      'Photos go to Google\'s Gemini (free tier) to recognise the '
                      'food; they aren\'t stored, but free-tier requests may be '
                      'used by Google to improve its models. Everything else in '
                      'the app stays on this phone.',
                      style: TextStyle(fontSize: 12.5, color: c.inkFaint, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.xl),
            const SectionLabel('Weight jumps'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'When every set reaches the top of its rep range, the next '
                    'session suggests this much more weight.',
                    style: AppText.muted(c),
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    children: [
                      for (final (i, inc) in _increments.indexed) ...[
                        if (i > 0) const SizedBox(width: Space.sm),
                        Expanded(
                          child: Pressable(
                            onTap: () => settings.setIncrement(inc),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: settings.increment == inc ? c.ink : c.surfaceRaised,
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                              child: Text(
                                Fmt.kg(inc),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: settings.increment == inc ? c.page : c.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xl),
            const SectionLabel('Your data'),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _Row(
                    icon: Icons.ios_share,
                    title: 'Export backup',
                    subtitle: 'Save a file to Drive, or send it to yourself',
                    onTap: () => _export(context),
                  ),
                  Divider(indent: 56, color: c.line),
                  _Row(
                    icon: Icons.download_outlined,
                    title: 'Restore from backup',
                    subtitle: 'Replaces what is on this phone',
                    onTap: () => _import(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.xs),
              child: Text(
                'Everything is stored on this phone only. Nothing is uploaded.',
                style: TextStyle(fontSize: 12.5, color: c.inkFaint),
              ),
            ),
            const SizedBox(height: Space.xl),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _Row(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Load sample data',
                    subtitle: '10 weeks of Push / Pull / Legs, to explore',
                    onTap: () => _sample(context),
                  ),
                  Divider(indent: 56, color: c.line),
                  _Row(
                    icon: Icons.delete_outline,
                    title: 'Erase everything',
                    color: c.danger,
                    onTap: () => _erase(context),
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

/// Protein and calorie targets, with a protein suggestion from your
/// latest weigh-in.
class _Targets extends StatefulWidget {
  const _Targets();

  @override
  State<_Targets> createState() => _TargetsState();
}

class _TargetsState extends State<_Targets> {
  final _settings = sl<SettingsRepository>();
  late final _protein = TextEditingController(
    text: _settings.proteinTarget?.toString() ?? '',
  );
  late final _kcal = TextEditingController(
    text: _settings.calorieTarget?.toString() ?? '',
  );

  Future<void> _save() => _settings.setTargets(
    protein: int.tryParse(_protein.text.trim()),
    calories: int.tryParse(_kcal.text.trim()),
  );

  @override
  void dispose() {
    _protein.dispose();
    _kcal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _protein,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Protein (g)'),
                  onChanged: (_) => _save(),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: TextField(
                  controller: _kcal,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Calories (kcal)'),
                  onChanged: (_) => _save(),
                ),
              ),
            ],
          ),
          StreamBuilder<List<BodyweightEntry>>(
            stream: sl<BodyRepository>().watchEntries(),
            builder: (context, snap) {
              final latest = snap.data?.lastOrNull;
              if (latest == null) {
                return Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(
                    'Log your bodyweight (Progress tab) for a protein suggestion.',
                    style: TextStyle(fontSize: 12.5, color: c.inkFaint),
                  ),
                );
              }
              final p = suggestedProtein(latest.weight);
              return Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Suggested: $p g protein (1.8 g × ${Fmt.kg(latest.weight)})',
                        style: TextStyle(fontSize: 12.5, color: c.inkMuted),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: c.accent),
                      onPressed: () {
                        _protein.text = '$p';
                        _save();
                      },
                      child: const Text('Use'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A row of equal, big choices; the selected one is solid ink.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.labels,
    required this.icons,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final List<IconData> icons;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: Space.sm),
          Expanded(
            child: Pressable(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 72,
                decoration: BoxDecoration(
                  color: i == selected ? c.ink : c.surface,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icons[i], size: 22, color: i == selected ? c.page : c.inkMuted),
                    const SizedBox(height: 6),
                    Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: i == selected ? c.page : c.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: color ?? c.ink),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: color ?? c.ink),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(color: c.inkMuted, fontSize: 13)),
    );
  }
}
