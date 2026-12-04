import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/di/injector.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/fmt.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/ui.dart';
import '../../data/food_repository.dart';
import '../../data/photo_estimator.dart';
import '../../data/settings_repository.dart';
import '../../domain/nutrition.dart';

/// Camera → estimate → review → log. Returns once done or cancelled.
Future<void> logFromPhoto(BuildContext context, DateTime day) async {
  final settings = sl<SettingsRepository>();
  if (settings.inviteCode.isEmpty) {
    final code = await promptText(
      context,
      title: 'Invite code',
      hint: 'The code you were given for photo estimates',
      action: 'Save',
    );
    if (code == null) return;
    await settings.setInviteCode(code);
  }
  if (!context.mounted) return;

  final source = await showAppSheet<ImageSource>(
    context,
    builder: (ctx) {
      final c = ctx.colors;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Photo of your meal', style: AppText.heading(c)),
          const SizedBox(height: 2),
          Text(
            'Take it from above, with the whole plate in view. You check '
            'and fix the amounts before anything is logged.',
            style: AppText.muted(c),
          ),
          const SizedBox(height: Space.xl),
          PrimaryButton(
            label: 'Take photo',
            icon: Icons.photo_camera_outlined,
            onPressed: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          const SizedBox(height: Space.sm),
          SecondaryButton(
            label: 'Choose from photos',
            icon: Icons.photo_library_outlined,
            onPressed: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      );
    },
  );
  if (source == null) return;

  // Resized on the phone: ~200 KB uploads fast on a weak connection and
  // is plenty for recognising food.
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1280,
    maxHeight: 1280,
    imageQuality: 80,
  );
  if (file == null || !context.mounted) return;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return;
  await PhotoReviewSheet.show(
    context,
    bytes: bytes,
    mime: file.mimeType ?? 'image/jpeg',
    day: day,
  );
}

class PhotoReviewSheet extends StatefulWidget {
  const PhotoReviewSheet({
    super.key,
    required this.bytes,
    required this.mime,
    required this.day,
  });

  final Uint8List bytes;
  final String mime;
  final DateTime day;

  static Future<void> show(
    BuildContext context, {
    required Uint8List bytes,
    required String mime,
    required DateTime day,
  }) => showAppSheet<void>(
    context,
    builder: (_) => PhotoReviewSheet(bytes: bytes, mime: mime, day: day),
  );

  @override
  State<PhotoReviewSheet> createState() => _PhotoReviewSheetState();
}

class _PhotoReviewSheetState extends State<PhotoReviewSheet> {
  late Future<PhotoEstimate> _estimate = _ask('');

  List<double>? _grams;
  List<bool>? _keep;
  bool _saving = false;

  Future<PhotoEstimate> _ask(String hint) => sl<PhotoEstimator>().estimate(
    widget.bytes,
    mime: widget.mime,
    code: sl<SettingsRepository>().inviteCode,
    hint: hint,
  );

  /// The AI guessed the wrong dish: the person says what it is, and the
  /// photo is estimated again with that as a fact.
  Future<void> _correct() async {
    final hint = await promptText(
      context,
      title: 'What is it?',
      hint: 'e.g. spinach with oil, سبانخ بزيت',
      action: 'Estimate again',
    );
    if (hint == null || hint.trim().isEmpty || !mounted) return;
    setState(() {
      _grams = null;
      _keep = null;
      _estimate = _ask(hint);
    });
  }

  Future<void> _log(PhotoEstimate e) async {
    setState(() => _saving = true);
    final repo = sl<FoodRepository>();
    for (var i = 0; i < e.items.length; i++) {
      if (!_keep![i] || _grams![i] <= 0) continue;
      await repo.logFood(e.items[i].food, _grams![i], widget.day);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: FutureBuilder<PhotoEstimate>(
        future: _estimate,
        builder: (context, snap) {
          final header = Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: Image.memory(widget.bytes, width: 64, height: 64, fit: BoxFit.cover),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('From your photo', style: AppText.heading(c)),
                    const SizedBox(height: 2),
                    Text(
                      snap.hasData
                          ? 'Check the amounts — photos can\'t see weight well.'
                          : snap.hasError
                          ? 'Couldn\'t estimate this one.'
                          : 'Looking at your plate… this can take up to a minute.',
                      style: AppText.muted(c),
                    ),
                  ],
                ),
              ),
            ],
          );

          if (snap.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: Space.xl),
                AppCard(
                  color: c.surfaceRaised,
                  child: Text(snap.error.toString(), style: AppText.body(c)),
                ),
                const Spacer(),
                SecondaryButton(label: 'Close', onPressed: () => Navigator.pop(context)),
              ],
            );
          }
          if (!snap.hasData) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: Space.xxl),
                Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: c.ink),
                  ),
                ),
              ],
            );
          }

          final e = snap.data!;
          _grams ??= [for (final i in e.items) i.grams];
          _keep ??= List.filled(e.items.length, true);
          final total = Macros.sum([
            for (var i = 0; i < e.items.length; i++)
              if (_keep![i]) e.items[i].food.per100g.forGrams(_grams![i]),
          ]);
          final count = _keep!.where((k) => k).length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: Space.lg),
              if (e.items.isEmpty)
                Expanded(
                  child: Text(
                    e.note.isEmpty ? 'No food found in this photo.' : e.note,
                    style: AppText.body(c),
                  ),
                )
              else
                Expanded(
                  child: ListView(
                    children: [
                      for (var i = 0; i < e.items.length; i++)
                        _ItemRow(
                          item: e.items[i],
                          grams: _grams![i],
                          keep: _keep![i],
                          onKeep: (v) => setState(() => _keep![i] = v),
                          onGrams: (g) => setState(() => _grams![i] = g),
                        ),
                      if (e.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.md),
                          child: Text(
                            e.note,
                            style: TextStyle(fontSize: 13, color: c.inkMuted, height: 1.4),
                          ),
                        ),
                    ],
                  ),
                ),
              Center(
                child: TextButton.icon(
                  onPressed: _saving ? null : _correct,
                  icon: Icon(Icons.edit_outlined, size: 18, color: c.inkMuted),
                  label: Text(
                    'Wrong food? Tell it what it is',
                    style: TextStyle(color: c.inkMuted, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                '${Fmt.kcal(total.kcal)} kcal  ·  ${total.protein.round()} g protein',
                textAlign: TextAlign.center,
                style: AppText.number(c, size: 18),
              ),
              const SizedBox(height: Space.md),
              PrimaryButton(
                label: count == 0 ? 'Nothing selected' : 'Log $count item${count == 1 ? '' : 's'}',
                icon: Icons.check_rounded,
                onPressed: count == 0 || _saving ? null : () => _log(e),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.grams,
    required this.keep,
    required this.onKeep,
    required this.onGrams,
  });

  final PhotoItem item;
  final double grams;
  final bool keep;
  final ValueChanged<bool> onKeep;
  final ValueChanged<double> onGrams;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = item.food.per100g.forGrams(grams);
    void step(double d) {
      HapticFeedback.selectionClick();
      onGrams((grams + d).clamp(0, 3000).toDouble());
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: keep ? 1 : 0.45,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            Checkbox(
              value: keep,
              activeColor: c.ink,
              checkColor: c.page,
              onChanged: (v) => onKeep(v ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.food.name,
                    style: AppText.body(c).copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (item.arabicName.isNotEmpty)
                    Text(
                      item.arabicName,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontSize: 14, color: c.inkMuted),
                    ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Tag(item.fromCatalog ? 'matched' : 'AI estimate'),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${m.kcal.round()} kcal · ${m.protein.round()} P',
                          style: TextStyle(fontSize: 12.5, color: c.inkMuted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _Small(icon: Icons.remove_rounded, onTap: () => step(-10)),
            SizedBox(
              width: 58,
              child: Text(
                '${grams.round()} g',
                textAlign: TextAlign.center,
                style: AppText.number(c, size: 16),
              ),
            ),
            _Small(icon: Icons.add_rounded, onTap: () => step(10)),
          ],
        ),
      ),
    );
  }
}

class _Small extends StatelessWidget {
  const _Small({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: false,
      scale: 0.88,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: c.ink),
      ),
    );
  }
}
