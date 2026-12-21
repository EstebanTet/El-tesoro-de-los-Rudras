import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../common/dkc_widgets.dart' show PendingAddressesNote;
import '../game_profile.dart';

/// Bottom-screen panel for Super Castlevania IV: the game's HUD moved below
/// (player and enemy bars, score, time, lives, hearts, sub-weapon and whip),
/// drawn by DSnes from RAM.
class Cv4Panel extends StatelessWidget {
  const Cv4Panel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  /// Both bars are 16 segments in the game (10h = full).
  static const segments = 16;

  static const playerColor = Color(0xFFE8A040);
  static const enemyColor = Color(0xFFE04848);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(values: values),
          const SizedBox(height: 18),
          _Bar(
            label: 'cv4_player'.tr,
            value: values['health'],
            color: playerColor,
          ),
          const SizedBox(height: 10),
          _Bar(
            label: 'cv4_enemy'.tr,
            value: values['boss_health'],
            color: enemyColor,
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Tile(
                    icon: Icons.favorite_rounded,
                    iconColor: enemyColor,
                    label: 'cv4_hearts'.tr,
                    value: _n(values['hearts']),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Tile(
                    icon: Icons.auto_fix_high_rounded,
                    iconColor: Snes.lavender,
                    label: 'cv4_subweapon'.tr,
                    value: cv4SubweaponName(values['subweapon']),
                    extra: cv4ShotLabel(values['shot']),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Tile(
                    icon: Icons.gesture_rounded,
                    iconColor: playerColor,
                    label: 'cv4_whip'.tr,
                    value: cv4WhipName(values['whip']),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const CropToggle(),
          PendingAddressesNote(profile: profile),
        ],
      ),
    );
  }

}

/// Sub-weapon in the HUD box ($008E), as measured on a real game: 1 dagger,
/// 2 axe, 3 holy water, 4 cross, 5 stopwatch. Names stay as in the game.
String cv4SubweaponName(int? v) => switch (v) {
      null => '?',
      0 => '—',
      1 => 'Dagger',
      2 => 'Axe',
      3 => 'Holy Water',
      4 => 'Cross',
      5 => 'Stopwatch',
      _ => '?',
    };

/// Shot multiplier icon next to the HUD ($0090): 1 = II, 2 = III.
String? cv4ShotLabel(int? v) => switch (v) {
      1 => 'II',
      2 => 'III',
      _ => null,
    };

/// Whip level ($0092): 0 leather, 1 chain, 2 morning star.
String cv4WhipName(int? v) => switch (v) {
      null => '?',
      0 => 'Leather',
      1 => 'Chain',
      2 => 'Morning Star',
      _ => '?',
    };

/// Score as the HUD shows it: the BCD bytes count tens, nine digits.
String cv4Score(int? bcd) =>
    bcd == null ? '?' : ((bcd * 10) % 1000000000).toString().padLeft(9, '0');

/// First room ($0086) of each block, 1 to B: a block runs up to the next
/// one's first room. Measured on a real game (continuing after a game over
/// restarts the block of the room and the HUD shows its number); rooms from
/// 44h on are not used (the game falls back to Block 1-1).
const cv4BlockFirstRooms = [0x00, 0x08, 0x0C, 0x12, 0x18, 0x1A, 0x23, 0x2A, 0x2E, 0x37, 0x3C];

/// The block number as the HUD writes it (1-9, then A and B). The part after
/// the dash is not in RAM, so only the block is shown.
String cv4Block(int? room) {
  if (room == null || room < 0 || room >= 0x44) return '?';
  final i = cv4BlockFirstRooms.lastIndexWhere((r) => room >= r);
  return (i + 1).toRadixString(16).toUpperCase();
}

/// Lives as the HUD's "P=" shows them: one less than $007C.
String cv4Lives(int? v) => v == null ? '?' : '${v > 0 ? v - 1 : 0}';

String _n(int? v) => v == null ? '?' : '$v';

const _tabular = [ui.FontFeature.tabularFigures()];

class _Header extends StatelessWidget {
  const _Header({required this.values});
  final Map<String, int?> values;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final score = values['score'];
    final time = values['time'];
    Widget cell(String label, String value, {Color? color, TextAlign align = TextAlign.start}) =>
        Column(
          crossAxisAlignment: switch (align) {
            TextAlign.end => CrossAxisAlignment.end,
            TextAlign.center => CrossAxisAlignment.center,
            _ => CrossAxisAlignment.start,
          },
          children: [
            Text(label, style: t.labelMedium?.copyWith(color: Snes.muted)),
            Text(value,
                style: t.headlineSmall?.copyWith(
                    color: color, fontWeight: FontWeight.w700, fontFeatures: _tabular)),
          ],
        );
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: cell('cv4_score'.tr, cv4Score(score)),
        ),
        Expanded(
          flex: 2,
          child: cell('cv4_block'.tr, cv4Block(values['stage']), align: TextAlign.center),
        ),
        Expanded(
          flex: 2,
          child: cell('cv4_time'.tr, time == null ? '?' : time.toString().padLeft(3, '0'),
              color: Snes.yellow, align: TextAlign.center),
        ),
        Expanded(
          flex: 2,
          child: cell('cv4_lives'.tr, cv4Lives(values['lives']), align: TextAlign.end),
        ),
      ],
    );
  }
}

/// A 16-segment bar like the game's PLAYER / ENEMY bars.
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.value, required this.color});
  final String label;
  final int? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = value?.clamp(0, Cv4Panel.segments);
    return Row(children: [
      SizedBox(
        width: 96,
        child: Text(label,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      ),
      Expanded(
        child: Row(children: [
          for (var i = 0; i < Cv4Panel.segments; i++)
            Expanded(
              child: Container(
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: v != null && i < v ? color : Snes.surface,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: Snes.edge),
                ),
              ),
            ),
        ]),
      ),
      SizedBox(
        width: 36,
        child: Text(v == null ? '?' : '$v',
            textAlign: TextAlign.end,
            style: t.titleSmall?.copyWith(color: Snes.muted, fontFeatures: _tabular)),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.extra,
  });
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: Snes.panel(color: Snes.surface),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 30),
          const SizedBox(height: 6),
          Text(value,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: (value.length > 6 ? t.titleLarge : t.headlineSmall)
                  ?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular)),
          if (extra != null)
            Text(extra!, style: t.titleSmall?.copyWith(color: Snes.yellow)),
          const SizedBox(height: 4),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.labelMedium?.copyWith(color: Snes.muted)),
        ],
      ),
    );
  }
}
