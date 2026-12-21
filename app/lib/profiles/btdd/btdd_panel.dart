import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../common/dkc_widgets.dart' show PendingAddressesNote;
import '../game_profile.dart';

/// Bottom-screen panel for Battletoads & Double Dragon: level, continues and,
/// for each player, the fighter, health, lives and score, read from RAM.
class BtddPanel extends StatelessWidget {
  const BtddPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  @override
  Widget build(BuildContext context) {
    final twoPlayers = (values['game_mode'] ?? 0) != 0 && btddFighterName(values['p2_character']) != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: _Cell(label: 'btdd_level'.tr, value: btddLevel(values['world'], values['level'])),
            ),
            Expanded(
              child: _Cell(
                label: 'btdd_continues'.tr,
                value: _n(values['continues']),
                align: CrossAxisAlignment.end,
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _PlayerCard(player: 1, values: values)),
                if (twoPlayers) ...[
                  const SizedBox(width: 12),
                  Expanded(child: _PlayerCard(player: 2, values: values)),
                ],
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

/// Fighters as the game names them ($000C / $000E); null for none (06h).
String? btddFighterName(int? v) => switch (v) {
      0 => 'Zitz',
      1 => 'Rash',
      2 => 'Pimple',
      3 => 'Billy',
      4 => 'Jimmy',
      _ => null,
    };

/// "World-level" from the two 0-based counters ($0032, $0034).
String btddLevel(int? world, int? level) =>
    world == null || level == null ? '?' : '${world + 1}-${level + 1}';

/// Score from its three BCD bytes: ($002E) ten thousands, ($002B) hundreds,
/// ($002A) units.
String btddScore(int? hi, int? mid, int? lo) =>
    hi == null || mid == null || lo == null ? '?' : '${hi * 10000 + mid * 100 + lo}'.padLeft(6, '0');

/// The game's health boxes ($003A / $003C): 6 when full (2Fh), each one 8
/// points, a started box counting as full; 0 when out (FFh).
const btddHealthBoxes = 6;

int btddBoxes(int? health) {
  if (health == null || health <= 0 || health == 0xFF) return 0;
  return ((health + 7) >> 3).clamp(0, btddHealthBoxes);
}

/// Lives as the game's hearts; null once out of lives (FFh).
String btddLives(int? v) => v == null ? '?' : (v == 0xFF ? '—' : '$v');

String _n(int? v) => v == null ? '?' : '$v';

const _tabular = [ui.FontFeature.tabularFigures()];

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value, this.align = CrossAxisAlignment.start});
  final String label;
  final String value;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: align, children: [
      Text(label, style: t.labelMedium?.copyWith(color: Snes.muted)),
      Text(value, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular)),
    ]);
  }
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.player, required this.values});
  final int player;
  final Map<String, int?> values;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = 'p$player';
    final boxes = btddBoxes(values['${p}_health']);
    final color = player == 1 ? Snes.green : Snes.blue;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Snes.surface,
        borderRadius: BorderRadius.circular(Snes.radius),
        border: Border.all(color: Snes.edge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('btdd_player'.trParams({'n': '$player'}),
              style: t.labelMedium?.copyWith(color: Snes.muted)),
          Text(btddFighterName(values['${p}_character']) ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 10),
          _Boxes(filled: boxes, color: color),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Cell(label: 'btdd_lives'.tr, value: btddLives(values['${p}_lives']))),
            Expanded(
              flex: 2,
              child: _Cell(
                label: 'btdd_score'.tr,
                value: btddScore(values['${p}_score_hi'], values['${p}_score_mid'], values['${p}_score_lo']),
                align: CrossAxisAlignment.end,
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// The game's six health boxes.
class _Boxes extends StatelessWidget {
  const _Boxes({required this.filled, required this.color});
  final int filled;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < btddHealthBoxes; i++)
          Expanded(
            child: Container(
              height: 22,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: i < filled ? color : Snes.surfaceHigh,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Snes.edge),
              ),
            ),
          ),
      ]);
}
