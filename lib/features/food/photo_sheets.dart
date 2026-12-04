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

  final photos = await showAppSheet<List<MealPhoto>>(
    context,
    builder: (_) => const _PhotoCollectSheet(),
  );
  if (photos == null || photos.isEmpty || !context.mounted) return;
  await PhotoReviewSheet.show(context, photos: photos, day: day);
}

/// Up to [room] photos from the camera or gallery. Resized on the phone:
/// ~200 KB each uploads fast on a weak connection and is plenty for
/// recognising food.
Future<List<MealPhoto>> _pick(ImageSource source, int room) async {
  const size = 1280.0;
  const quality = 80;
  final picker = ImagePicker();
  final files = source == ImageSource.gallery && room > 1
      ? await picker.pickMultiImage(
          maxWidth: size,
          maxHeight: size,
          imageQuality: quality,
          limit: room,
        )
      : [
          ?await picker.pickImage(
            source: source,
            maxWidth: size,
            maxHeight: size,
            imageQuality: quality,
          ),
        ];
  return [
    for (final f in files.take(room))
      (bytes: await f.readAsBytes(), mime: f.mimeType ?? 'image/jpeg'),
  ];
}

/// One meal can be several plates: collect a photo of each, then estimate
/// them together in one request.
class _PhotoCollectSheet extends StatefulWidget {
  const _PhotoCollectSheet();

  @override
  State<_PhotoCollectSheet> createState() => _PhotoCollectSheetState();
}

class _PhotoCollectSheetState extends State<_PhotoCollectSheet> {
  final _photos = <MealPhoto>[];

  int get _room => PhotoEstimator.maxPhotos - _photos.length;

  Future<void> _add(ImageSource source) async {
    final picked = await _pick(source, _room);
    if (mounted && picked.isNotEmpty) setState(() => _photos.addAll(picked));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final any = _photos.isNotEmpty;
    final full = _room == 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Photo of your meal', style: AppText.heading(c)),
        const SizedBox(height: 2),
        Text(
          any
              ? full
                    ? 'That\'s the most for one meal. Estimate them together.'
                    : 'Another plate? Add it, or estimate now.'
              : 'Take it from above, with the whole plate in view. Eating a few '
                    'things? Add a photo of each plate. You check and fix the '
                    'amounts before anything is logged.',
          style: AppText.muted(c),
        ),
        if (any) ...[
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (var i = 0; i < _photos.length; i++)
                _Thumb(
                  bytes: _photos[i].bytes,
                  onRemove: () => setState(() => _photos.removeAt(i)),
                ),
            ],
          ),
        ],
        const SizedBox(height: Space.xl),
        if (any) ...[
          PrimaryButton(
            label: _photos.length == 1 ? 'Estimate' : 'Estimate ${_photos.length} photos',
            icon: Icons.arrow_forward_rounded,
            onPressed: () => Navigator.pop(context, List.of(_photos)),
          ),
          if (!full) ...[
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Take another',
                    icon: Icons.photo_camera_outlined,
                    onPressed: () => _add(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: SecondaryButton(
                    label: 'From photos',
                    icon: Icons.photo_library_outlined,
                    onPressed: () => _add(ImageSource.gallery),
                  ),
                ),
              ],
            ),
          ],
        ] else ...[
          PrimaryButton(
            label: 'Take photo',
            icon: Icons.photo_camera_outlined,
            onPressed: () => _add(ImageSource.camera),
          ),
          const SizedBox(height: Space.sm),
          SecondaryButton(
            label: 'Choose from photos',
            icon: Icons.photo_library_outlined,
            onPressed: () => _add(ImageSource.gallery),
          ),
        ],
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes, required this.onRemove});

  final Uint8List bytes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.md),
          child: Image.memory(bytes, width: 72, height: 72, fit: BoxFit.cover),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Semantics(
            label: 'Remove photo',
            button: true,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: c.ink,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.page, width: 2),
                ),
                child: Icon(Icons.close_rounded, size: 15, color: c.page),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PhotoReviewSheet extends StatefulWidget {
  const PhotoReviewSheet({super.key, required this.photos, required this.day});

  final List<MealPhoto> photos;
  final DateTime day;

  static Future<void> show(
    BuildContext context, {
    required List<MealPhoto> photos,
    required DateTime day,
  }) => showAppSheet<void>(
    context,
    builder: (_) => PhotoReviewSheet(photos: photos, day: day),
  );

  @override
  State<PhotoReviewSheet> createState() => _PhotoReviewSheetState();
}

class _PhotoReviewSheetState extends State<PhotoReviewSheet> {
  late Future<PhotoEstimate> _estimate = _ask('');

  List<double>? _grams;
  List<bool>? _keep;
  bool _saving = false;

  /// What the person said the food is, if they corrected the AI.
  String _hint = '';

  Future<PhotoEstimate> _ask(String hint) => sl<PhotoEstimator>().estimate(
    widget.photos,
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
      _hint = hint.trim();
      _estimate = _ask(_hint);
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
          final loading = snap.connectionState != ConnectionState.done;
          final header = Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.md),
                    child: Image.memory(
                      widget.photos.first.bytes,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  if (widget.photos.length > 1)
                    Positioned(
                      right: -6,
                      bottom: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.ink,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.page, width: 2),
                        ),
                        child: Text(
                          '${widget.photos.length}',
                          style: TextStyle(
                            color: c.page,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.photos.length == 1 ? 'From your photo' : 'From your photos',
                      style: AppText.heading(c),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      loading
                          ? _hint.isEmpty
                                ? 'Looking at your plate… this can take up to a minute.'
                                : 'Estimating again as “$_hint”… up to a minute.'
                          : snap.hasError
                          ? 'Couldn\'t estimate this one.'
                          : 'Check the amounts — photos can\'t see weight well.',
                      style: AppText.muted(c),
                    ),
                  ],
                ),
              ),
            ],
          );

          // Checked first: after "Wrong food?" the old answer is still in
          // the snapshot while the new one loads.
          if (loading) {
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
