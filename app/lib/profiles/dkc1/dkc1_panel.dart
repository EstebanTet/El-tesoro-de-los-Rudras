import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/dkc_game.dart';
import '../common/dkc_icons.dart';
import '../common/dkc_kong_tracker.dart';
import '../common/dkc_progress.dart';
import '../common/dkc_widgets.dart';
import '../game_profile.dart';
import 'dkc1_levels.dart';

/// Bottom-screen panel for Donkey Kong Country (the first one).
///
/// In a level: KONG letters, bonus rooms and whether it is cleared. On the
/// map: progress of every world. DKC1 has no DK Coin, so there is none here.
/// Animal tokens and lives are in the bottom bar.
/// Level, scene and KONG decoding for Donkey Kong Country.
class Dkc1Game extends DkcGame {
  const Dkc1Game();

  /// World maps (0xE6-0xED) and Cranky / Funky (0xEE-0xF9) entrance ids
  /// (Yoshifanatic1 disassembly, Misc_Defines_DKC1.asm).
  @override
  bool? inLevel(Map<String, int?> values) {
    final e = values['entrance_id'];
    if (e == null) return null;
    return !(e >= 0xE6 && e <= 0xF9);
  }

  @override
  int? level(Map<String, int?> values) => dkc1NormalizeLevel(values['level_id']);

  static const kongMasks = [0x08, 0x04, 0x02, 0x01];
  static const kongAll = 0x10;

  @override
  int? kong(Map<String, int?> values) =>
      dkcKongBits(values['kong_letters'], masks: kongMasks, allMask: kongAll);
}

class Dkc1Panel extends StatelessWidget {
  const Dkc1Panel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const game = Dkc1Game();

  @override
  Widget build(BuildContext context) {
    bool? flag(int id, int mask) {
      final v = values['stage_flags.$id'];
      return v == null ? null : v & mask != 0;
    }

    final kongs = DkcKongTracker.levelsOf(profile.id);
    final worlds = [
      for (final w in dkc1Worlds)
        DkcWorldInfo(w.name, [
          for (final l in w.levels)
            DkcLevelInfo(
              name: l.name,
              cleared: flag(l.id, 0x01),
              bonus: [for (final m in l.bonusMasks) flag(l.id, m)],
              kong: kongs?[l.id],
              hasKong: !l.boss,
            ),
        ]),
    ];
    (int, int)? current;
    final id = game.level(values);
    for (var wi = 0; wi < dkc1Worlds.length && current == null; wi++) {
      final li = dkc1Worlds[wi].levels.indexWhere((l) => l.id == id);
      if (li >= 0) current = (wi, li);
    }
    return DkcProgressPanel(
      worlds: worlds,
      current: current,
      onMap: !DkcKongTracker.inLevelOf(profile.id, game, values),
      kong: KongLetters(bits: game.kong(values)),
      totals: [
        DkcTotal('Rambi', values['token_rambi'], const DkcTokenIcon('R')),
        DkcTotal('Expresso', values['token_expresso'], const DkcTokenIcon('Ex')),
        DkcTotal('Winky', values['token_winky'], const DkcTokenIcon('W')),
        DkcTotal('Enguarde', values['token_enguarde'], const DkcTokenIcon('En')),
        DkcTotal('lives'.tr, values['lives'], const DkcBalloonIcon()),
      ],
    );
  }
}
