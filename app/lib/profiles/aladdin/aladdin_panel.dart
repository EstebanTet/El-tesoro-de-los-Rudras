import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../bottom/tile_icon_controller.dart';
import '../common/crop_toggle.dart';
import '../common/dkc_widgets.dart' show PendingAddressesNote;
import '../game_profile.dart';
import 'aladdin_gems.dart';

/// Bottom-screen panel for Aladdin: the game's HUD moved below (lives,
/// hearts, apples and gems) plus the level and the red gems of the stage,
/// read from RAM.
///
/// With the in-app emulator the icons and digits are the game's own HUD
/// tiles, read from its video RAM while a level is played (see `tiles` in
/// assets/profiles/aladdin.json); nothing from the game is stored. With
/// RetroArch (no video RAM) DSnes draws its own icons and text.
class AladdinPanel extends StatelessWidget {
  const AladdinPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const healthColor = Color(0xFFE8384F);
  static const appleColor = Color(0xFFE23B3B);
  static const gemColor = Color(0xFFF0A030);
  static const sand = Color(0xFFF6D68A);

  /// Agrabah at dusk, behind the HUD.
  static const _sky = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1B1240), Color(0xFF4A1E5E), Color(0xFF9A3B4A), Color(0xFFD9813F)],
    stops: [0, 0.45, 0.8, 1],
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final label = t.labelLarge?.copyWith(
      color: sand,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: _sky),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Lives: Aladdin's HUD figure and the count the HUD shows.
                _GameIcon(
                  id: 'aladdin',
                  scale: 3,
                  fallback: const Icon(Icons.person_rounded, color: sand, size: 64),
                ),
                const SizedBox(width: 8),
                Text('×', style: t.headlineSmall?.copyWith(color: sand)),
                const SizedBox(width: 6),
                _GameNumber(aladdinLives(values['lives']), scale: 3),
                const SizedBox(width: 18),
                Expanded(child: _Hearts(current: values['hp'], max: values['hp_max'])),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('aladdin_level'.tr.toUpperCase(), style: label),
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _GameNumber(aladdinLevel(values['chapter']), scale: 3),
                    if (aladdinStage(values['chapter'], values['stage']) case final stage?) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text('-', style: t.headlineSmall?.copyWith(color: sand)),
                      ),
                      _GameNumber(stage, scale: 3),
                    ],
                  ]),
                ]),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Counter(
                      icon: 'apple',
                      fallback: const Icon(Icons.apple, color: appleColor, size: 48),
                      value: _n(values['apples']),
                      label: 'aladdin_apples'.tr,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Counter(
                      icon: 'gem',
                      fallback: const Icon(Icons.diamond_rounded, color: gemColor, size: 48),
                      value: _n(values['gems']),
                      label: 'aladdin_gems'.tr,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _RedGems(
              taken: aladdinStageGems(values['chapter'], values['stage'], values['red_gems']),
              chapter: aladdinChapterGems(values['chapter'], values['red_gems']),
            ),
            const SizedBox(height: 10),
            const CropToggle(),
            PendingAddressesNote(profile: profile),
          ],
        ),
      ),
    );
  }
}

/// The level number: the chapter counter ($035C) starts at 0.
String aladdinLevel(int? chapter) => chapter == null ? '?' : '${chapter + 1}';

/// The stage within the level ($035D, from 0); null when unknown or when the
/// level has only one (the carpet ride).
String? aladdinStage(int? chapter, int? stage) {
  if (chapter == null || stage == null || chapter >= aladdinRedGems.length) return null;
  return aladdinRedGems[chapter].length > 1 ? '${stage + 1}' : null;
}

/// The lives the HUD shows: one less than the counter ($0364).
String aladdinLives(int? lives) => lives == null ? '?' : '${lives > 0 ? lives - 1 : 0}';

String _n(int? v) => v == null ? '?' : '$v';

const _tabular = [ui.FontFeature.tabularFigures()];

/// One of the game's HUD tiles ([id] in the profile's `tiles`), drawn
/// pixel-sharp at [scale] logical pixels per SNES pixel, or [fallback]
/// before the game has loaded it or with RetroArch.
class _GameIcon extends StatelessWidget {
  const _GameIcon({required this.id, required this.scale, required this.fallback});
  final String id;
  final double scale;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<TileIconController>()) return fallback;
    final icons = Get.find<TileIconController>();
    return Obx(() {
      final img = icons.image(id);
      if (img == null) return fallback;
      return RawImage(
        image: img,
        width: img.width * scale,
        height: img.height * scale,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
    });
  }
}

/// [text] in the game's HUD digits (`digit_0` … `digit_9`), or in DSnes'
/// font when a digit is missing (RetroArch, or not loaded yet).
class _GameNumber extends StatelessWidget {
  const _GameNumber(this.text, {required this.scale});
  final String text;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.displaySmall?.copyWith(
          color: AladdinPanel.sand,
          fontWeight: FontWeight.w800,
          fontFeatures: _tabular,
        );
    final fallback = Text(text, style: style);
    if (!Get.isRegistered<TileIconController>() || !RegExp(r'^\d+$').hasMatch(text)) {
      return fallback;
    }
    final icons = Get.find<TileIconController>();
    return Obx(() {
      final digits = [for (final c in text.split('')) icons.image('digit_$c')];
      if (digits.contains(null)) return fallback;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        for (final img in digits)
          RawImage(
            image: img,
            width: img!.width * scale,
            height: img.height * scale,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.none,
          ),
      ]);
    });
  }
}

/// One heart per point of maximum health, filled up to the current health:
/// the HUD's full and empty heart tiles, or DSnes' hearts.
class _Hearts extends StatelessWidget {
  const _Hearts({required this.current, required this.max});
  final int? current;
  final int? max;

  /// More than this would not fit; the game's maximum is lower.
  static const limit = 10;

  @override
  Widget build(BuildContext context) {
    final m = (max ?? 0).clamp(0, limit);
    if (m == 0) {
      return Text('?', style: Theme.of(context).textTheme.headlineSmall);
    }
    final c = (current ?? 0).clamp(0, m);
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (var i = 0; i < m; i++)
        i < c
            ? const _GameIcon(
                id: 'heart',
                scale: 3,
                fallback: Icon(Icons.favorite_rounded, color: AladdinPanel.healthColor, size: 30),
              )
            : const _GameIcon(
                id: 'heart_empty',
                scale: 3,
                fallback: Icon(Icons.favorite_border_rounded, color: Color(0xFF7A3040), size: 30),
              ),
    ]);
  }
}

/// A HUD item (apples, gems): its icon, the count and a label.
class _Counter extends StatelessWidget {
  const _Counter({
    required this.icon,
    required this.fallback,
    required this.value,
    required this.label,
  });
  final String icon;
  final Widget fallback;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x66120A26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AladdinPanel.sand.withValues(alpha: 0.45), width: 1.5),
      ),
      // Scaled down where the panel is short (e.g. large text or ten hearts).
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            _GameIcon(id: icon, scale: 4, fallback: fallback),
            const SizedBox(width: 12),
            _GameNumber(value, scale: 3),
          ]),
          const SizedBox(height: 8),
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.labelLarge?.copyWith(
              color: AladdinPanel.sand,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ]),
      ),
    );
  }
}

/// The red gems of the stage, left to right as the player meets them: lit
/// when taken, an empty outline when still to find, and the level's count.
class _RedGems extends StatelessWidget {
  const _RedGems({required this.taken, required this.chapter});
  final List<bool>? taken;
  final (int, int)? chapter;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final gems = taken;
    final label = t.labelLarge?.copyWith(
      color: AladdinPanel.sand,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x66120A26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AladdinPanel.sand.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(
              'aladdin_red_gems'.tr.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: label,
            ),
          ),
          if (gems == null || gems.isNotEmpty)
            Text(
              gems == null ? '?' : '${gems.where((g) => g).length} / ${gems.length}',
              style: t.titleLarge?.copyWith(
                color: AladdinPanel.sand,
                fontWeight: FontWeight.w800,
                fontFeatures: _tabular,
              ),
            ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 34,
          child: gems == null
              ? null
              : gems.isEmpty
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'aladdin_no_red_gems'.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodyLarge?.copyWith(color: Colors.white70),
                      ),
                    )
                  : FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Row(children: [
                        for (final g in gems)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: CustomPaint(size: const Size(42, 33), painter: _RedGemPainter(g)),
                          ),
                      ]),
                    ),
        ),
        if (chapter case (final n, final total)) ...[
          const SizedBox(height: 4),
          Text(
            'aladdin_red_gems_level'.trParams({'n': '$n', 'total': '$total'}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodyMedium?.copyWith(color: Colors.white70, fontFeatures: _tabular),
          ),
        ],
      ]),
    );
  }
}

/// A red gem in big pixels, drawn by DSnes: the game's is a sprite, which the
/// panel cannot read. Only its outline when it was not [taken].
class _RedGemPainter extends CustomPainter {
  const _RedGemPainter(this.taken);
  final bool taken;

  /// o outline, l light, m middle, d dark.
  static const _rows = [
    '...oooooooo...',
    '..ollmmmmddo..',
    '.ollmllmmmddo.',
    'oooooooooooooo',
    'ommlmmmmmmdddo',
    '.ommlmmmmddmo.',
    '..ommlmmddmo..',
    '...ommlmdmo...',
    '....ommmmo....',
    '.....ommo.....',
    '......oo......',
  ];
  static const _taken = {
    'o': Color(0xFF6E0A1E),
    'l': Color(0xFFFFB3BE),
    'm': Color(0xFFF03048),
    'd': Color(0xFFB0142E),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / _rows.first.length;
    final h = size.height / _rows.length;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < _rows.length; y++) {
      for (var x = 0; x < _rows[y].length; x++) {
        final c = _rows[y][x];
        final color = taken ? _taken[c] : (c == 'o' ? const Color(0xFFA8788A) : null);
        if (color == null) continue;
        canvas.drawRect(Rect.fromLTWH(x * w, y * h, w, h), paint..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_RedGemPainter old) => old.taken != taken;
}
