import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../dkc1/dkc1_panel.dart';
import '../dkc2/dkc2_panel.dart';
import '../dkc3/dkc3_panel.dart';
import '../profile_engine.dart';
import 'dkc_game.dart';

/// Remembers the KONG letters taken in each Donkey Kong Country level.
///
/// The games keep KONG letters only for the level being played, so the
/// bottom screen records them: when the count of letters grows during a
/// level, the best run per level is saved (get_storage container
/// [storageName], one map per game). Shared by every save file of a game.
///
/// It also remembers whether the game is in a level, so that screen
/// transitions the game cannot be told apart in keep the previous view.
class DkcKongTracker extends GetxService {
  DkcKongTracker(this.engine, {GetStorage? box})
      : _box = box ?? GetStorage(storageName);

  static const storageName = 'dsnes_dkc';

  static const games = <String, DkcGame>{
    'dkc1': Dkc1Game(),
    'dkc2': Dkc2Game(),
    'dkc3': Dkc3Game(),
  };

  final ProfileEngine engine;
  final GetStorage _box;

  /// Best K/O/N/G bits per game, by level id.
  final best = <String, Map<int, int>>{}.obs;

  /// Last known "in a level" answer per game.
  final _inLevel = <String, bool>{};

  String? _lastGame;
  int? _lastLevel;
  int? _lastBits;
  Worker? _worker;

  @override
  void onInit() {
    super.onInit();
    for (final id in games.keys) {
      final raw = _box.read<Map>('kong_$id');
      best[id] = {
        for (final e in (raw ?? const {}).entries)
          if (int.tryParse(e.key.toString()) case final int level)
            if (e.value is int) level: e.value as int,
      };
    }
    _worker = ever(engine.values, (_) => update(Map.of(engine.values)));
  }

  /// One poll of [values] for the current profile.
  void update(Map<String, int?> values) {
    final id = engine.profile.value?.id;
    final game = games[id];
    if (id == null || game == null) {
      _lastGame = null;
      return;
    }
    final inLevel = inLevelFor(id, game, values);
    final level = inLevel ? game.level(values) : null;
    final bits = game.kong(values);
    if (id == _lastGame &&
        level != null &&
        level == _lastLevel &&
        bits != null &&
        _lastBits != null &&
        dkcKongCount(bits) > dkcKongCount(_lastBits!)) {
      _record(id, level, bits);
    }
    _lastGame = id;
    _lastLevel = level;
    _lastBits = bits;
  }

  /// In a level, keeping the previous answer while the game cannot tell.
  bool inLevelFor(String id, DkcGame game, Map<String, int?> values) {
    final now = game.inLevel(values);
    if (now != null) _inLevel[id] = now;
    return _inLevel[id] ?? false;
  }

  void _record(String id, int level, int bits) {
    final levels = Map.of(best[id] ?? const <int, int>{});
    final old = levels[level];
    if (old != null && dkcKongCount(old) >= dkcKongCount(bits)) return;
    levels[level] = bits;
    best[id] = levels;
    _box.write('kong_$id', {for (final e in levels.entries) '${e.key}': e.value});
  }

  /// Saved KONG bits of game [id] by level id; null without a tracker
  /// (tests, previews).
  static Map<int, int>? levelsOf(String id) =>
      Get.isRegistered<DkcKongTracker>() ? Get.find<DkcKongTracker>().best[id] : null;

  /// [DkcGame.inLevel] with the tracker's memory when there is one.
  static bool inLevelOf(String id, DkcGame game, Map<String, int?> values) {
    if (Get.isRegistered<DkcKongTracker>()) {
      return Get.find<DkcKongTracker>().inLevelFor(id, game, values);
    }
    return game.inLevel(values) ?? false;
  }

  @override
  void onClose() {
    _worker?.dispose();
    super.onClose();
  }
}
