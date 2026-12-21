import 'dart:async';

import 'package:get/get.dart';

/// Holds back HP changes in battle. The game works out the damage and
/// writes the new HP before the attack animation lands, so showing it at
/// once would tell the player the result early. A changed value is shown
/// only after [delay]; the first value seen for a slot (a new battle, or a
/// different max HP in that slot) is shown at once.
class SmrpgHpDelay extends GetxController {
  SmrpgHpDelay({this.delay = const Duration(milliseconds: 1800)});

  final Duration delay;

  /// Bumped whenever a held-back value is released, to rebuild the view.
  final tick = 0.obs;

  final _shown = <String, int>{};
  final _target = <String, int>{};
  final _max = <String, int>{};
  final _timers = <String, Timer>{};

  /// HP to show now for [key] (e.g. "enemy.2"), whose current value in RAM
  /// is [hp] out of [hpMax].
  int hp(String key, int hp, int hpMax) {
    if (_max[key] != hpMax || !_shown.containsKey(key)) {
      _timers.remove(key)?.cancel();
      _max[key] = hpMax;
      _shown[key] = hp;
      _target[key] = hp;
      return hp;
    }
    if (_target[key] != hp) {
      _target[key] = hp;
      _timers.remove(key)?.cancel();
      if (hp == _shown[key]) return hp;
      _timers[key] = Timer(delay, () {
        _timers.remove(key);
        _shown[key] = hp;
        tick.value++;
      });
    }
    return _shown[key]!;
  }

  /// Forgets every slot (the battle ended).
  void reset() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _shown.clear();
    _target.clear();
    _max.clear();
  }

  @override
  void onClose() {
    reset();
    super.onClose();
  }
}
