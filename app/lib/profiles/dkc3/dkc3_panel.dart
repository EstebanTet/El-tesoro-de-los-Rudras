import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/dkc_game.dart';
import '../common/dkc_icons.dart';
import '../common/dkc_kong_tracker.dart';
import '../common/dkc_progress.dart';
import '../common/dkc_widgets.dart';
import '../game_profile.dart';
import 'dkc3_levels.dart';

/// Bottom-screen panel for Donkey Kong Country 3.
///
/// In a level: KONG letters, DK Coin, bonus rooms (each one gives a Bonus
/// Coin) and whether it is cleared. On the map: progress of every world.
/// The bottom page shows the box art while no save is loaded.
/// Level, scene and KONG decoding for Donkey Kong Country 3.
class Dkc3Game extends DkcGame {
  const Dkc3Game();

  /// Code banks of the level main loop (bonus rooms and bosses included) and
  /// of the map (USA v1.0, see assets/profiles/dkc3.json). Other banks run
  /// screen transitions, such as the one after a bonus room: those keep the
  /// previous view instead of flashing the map.
  static const levelBank = 0xB3;
  static const mapBank = 0xB4;

  @override
  bool? inLevel(Map<String, int?> values) => switch (values['game_mode_bank']) {
        levelBank => true,
        mapBank => false,
        _ => null,
      };

  @override
  int? level(Map<String, int?> values) => values['parent_level'];

  @override
  int? kong(Map<String, int?> values) => dkcKongBits(values['kong_letters']);
}

class Dkc3Panel extends StatelessWidget {
  const Dkc3Panel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const game = Dkc3Game();

  @override
  Widget build(BuildContext context) {
    bool? flag(int id, int mask) {
      final v = values['level_flags.$id'];
      return v == null ? null : v & mask != 0;
    }

    final kongs = DkcKongTracker.levelsOf(profile.id);
    final worlds = [
      for (final w in dkc3Worlds)
        DkcWorldInfo(w.name, [
          for (final l in w.levels)
            DkcLevelInfo(
              name: l.name,
              cleared: flag(l.id, 0x02),
              hasDkCoin: l.hasDkCoin,
              dkCoin: flag(l.id, 0x20),
              bonus: [for (var i = 0; i < l.bonusCount; i++) flag(l.id, dkc3BonusMasks[i])],
              kong: kongs?[l.id],
              hasKong: !l.boss,
            ),
        ]),
    ];
    (int, int)? current;
    final id = game.level(values);
    for (var wi = 0; wi < dkc3Worlds.length && current == null; wi++) {
      final li = dkc3Worlds[wi].levels.indexWhere((l) => l.id == id);
      if (li >= 0) current = (wi, li);
    }
    return DkcProgressPanel(
      worlds: worlds,
      current: current,
      onMap: !DkcKongTracker.inLevelOf(profile.id, game, values),
      kong: KongLetters(bits: game.kong(values)),
      bonusIcon: const DkcCoinIcon(DkcCoin.bonus),
      totals: [
        DkcTotal('Bear Coins', values['bear_coins'], const DkcCoinIcon(DkcCoin.bear)),
        DkcTotal('Bonus Coins', values['bonus_coins'], const DkcCoinIcon(DkcCoin.bonus)),
        DkcTotal('DK Coins', values['dk_coins'], const DkcCoinIcon(DkcCoin.dk)),
        DkcTotal('Banana Birds', values['banana_birds'], const Icon(Icons.flutter_dash, color: Color(0xFFF5C02E))),
        DkcTotal('lives'.tr, values['lives'], const DkcBalloonIcon()),
      ],
    );
  }
}
