import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../data/program_setup.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../program/program_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _busy = false;

  Future<void> _done([String to = '/today']) async {
    await sl<SettingsRepository>().setOnboarded();
    if (mounted) context.go(to);
  }

  Future<void> _custom() async {
    final id = await sl<TrainingRepository>().addDay('Day 1');
    await _done('/program');
    if (mounted) await context.push('/day/$id');
  }

  Future<void> _sample() async {
    setState(() => _busy = true);
    await sl<ProgramSetup>().seedSampleData();
    await _done();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xxl, Space.gutter, Space.xl),
          children: [
            Reveal(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Mark(),
                  const SizedBox(height: Space.xl),
                  Text(
                    'Beat last time.',
                    style: AppText.display(c).copyWith(fontSize: 46, height: 1.05),
                  ),
                  const SizedBox(height: Space.md),
                  Text(
                    'Every set opens with what you did last session and the '
                    'number to beat. Log it with one tap. Watch the line go up.',
                    style: AppText.body(c).copyWith(color: c.inkMuted, fontSize: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xxl),
            Reveal(
              index: 1,
              child: Text('SET UP YOUR PROGRAM', style: AppText.label(c)),
            ),
            const SizedBox(height: Space.md),
            Reveal(
              index: 2,
              child: TemplateList(onCustom: _custom, onApplied: _done),
            ),
            const SizedBox(height: Space.lg),
            Center(
              child: TextButton(
                onPressed: _busy ? null : _sample,
                child: Text(
                  _busy ? 'Building sample history…' : 'Just looking? Explore with sample data',
                  style: TextStyle(color: c.inkMuted, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The wordmark: three rising bars (sets getting heavier) and the name.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, h) in const [12.0, 18.0, 26.0].indexed) ...[
          Container(
            width: 7,
            height: h,
            decoration: BoxDecoration(
              color: i == 2 ? c.accent : c.ink,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 3),
        ],
        const SizedBox(width: 6),
        Text(
          'OVERLOAD',
          style: TextStyle(
            fontFamily: 'Barlow',
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: 2.2,
            height: 1,
            color: c.ink,
          ),
        ),
      ],
    );
  }
}
