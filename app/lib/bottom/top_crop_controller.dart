import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../profiles/game_profile.dart';
import '../profiles/profile_engine.dart';
import 'achievements_controller.dart';

/// Crops the in-app emulator's top-screen picture to the profile's
/// `topCrop` while in a level (e.g. SMK's race view, its map
/// half being on the bottom screen). The player can turn it off, and the
/// whole picture comes back while the achievements tab covers the panel, so
/// the game's counters are always on one of the screens. RetroArch is not
/// affected.
class TopCropController extends GetxService {
  TopCropController(this.engine,
      {this.achievements, MethodChannel? channel, GetStorage? storage})
      : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu'),
        _box = storage ?? GetStorage(storageName);

  static const storageName = 'dsnes_view';
  static const _key = 'topCrop';

  final ProfileEngine engine;
  final AchievementsController? achievements;
  final MethodChannel _channel;
  final GetStorage _box;

  /// Player's choice; on by default.
  late final enabled = (_box.read<bool>(_key) ?? true).obs;

  TopCrop? _sent;
  bool _started = false;
  final _workers = <Worker>[];

  @override
  void onInit() {
    super.onInit();
    _workers
      ..add(ever(engine.values, (_) => _apply()))
      ..add(ever(engine.profile, (_) => _apply()))
      ..add(ever(enabled, (bool v) {
        _box.write(_key, v);
        _apply();
      }));
    final ra = achievements;
    if (ra != null) {
      _workers
        ..add(ever(ra.tab, (_) => _apply()))
        ..add(ever(engine.config, (_) => _apply()));
    }
  }

  /// The achievements tab is open in place of the game's panel.
  bool get _panelCovered {
    final ra = achievements;
    return ra != null && ra.enabled && ra.tab.value == BottomTab.achievements;
  }

  void toggle() => enabled.value = !enabled.value;

  /// The crop the top screen should have now, null for none.
  static TopCrop? wanted(ProfileEngine e, bool enabled) {
    final p = e.profile.value;
    final c = p?.topCrop;
    if (p == null || c == null || !enabled) return null;
    final on = c.scene != null ? c.scene!.inLevel(e.values) : e.inLevel();
    if (on != true) return null;
    return c;
  }

  Future<void> _apply() async {
    final w = wanted(engine, enabled.value && !_panelCovered);
    if (identical(w, _sent) && _started) return;
    _sent = w;
    _started = true;
    try {
      await _channel.invokeMethod('setCrop', {
        'y': w?.y ?? 0,
        'h': w?.h ?? 0,
        'clean': w?.cleans ?? false,
        'hideBg': w?.hideBg ?? 0,
        'bgModes': w?.hideBgModes ?? 1,
        'cleanLines': w?.cleanLines ?? 0,
        'objPalette': w?.objPalette ?? -1,
        'objNameselect': w?.objNameselect ?? 0,
        'objTiles': w?.objTiles ?? const <int>[],
        'mathOffModes': w?.mathOffModes ?? 0,
        'fill': w?.fill ?? false,
      });
    } on PlatformException {
      // No emulator running.
    } on MissingPluginException {
      // Tests, or RetroArch only.
    }
  }

  @override
  void onClose() {
    for (final w in _workers) {
      w.dispose();
    }
    super.onClose();
  }
}
