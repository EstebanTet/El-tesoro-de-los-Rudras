import 'dart:async';
import 'dart:typed_data';

import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/memory/block_planner.dart';
import '../core/memory/in_app_emu_source.dart';
import '../core/memory/memory_source.dart';
import 'game_profile.dart';

/// Polls the [MemorySource] at `pollHz`: its status about once per second, and
/// every tick what [profile] watches.
class ProfileEngine extends GetxService {
  ProfileEngine(this.profile, AppConfig config, {MemorySource? source})
      : config = config.obs,
        _source = source ?? InAppEmuSource();

  final GameProfile profile;
  final Rx<AppConfig> config;
  final MemorySource _source;

  Timer? _timer;
  bool _busy = false;
  DateTime _lastStatus = DateTime.fromMillisecondsSinceEpoch(0);

  final status = CoreStatus.unknown.obs;
  final values = <String, int?>{}.obs;

  bool get hasGame => status.value.hasContent;

  @override
  void onInit() {
    super.onInit();
    _restart();
  }

  void applyConfig(AppConfig c) {
    final old = config.value;
    config.value = c;
    if (old.pollHz != c.pollHz) _restart();
  }

  void _restart() {
    _timer?.cancel();
    _lastStatus = DateTime.fromMillisecondsSinceEpoch(0);
    final period = Duration(milliseconds: (1000 / config.value.pollHz).round());
    _timer = Timer.periodic(period, (_) => _tick());
  }

  Future<void> _tick() async {
    if (_busy) return; // the previous poll has not ended
    _busy = true;
    try {
      final now = DateTime.now();
      if (!hasGame || now.difference(_lastStatus) > const Duration(seconds: 1)) {
        _lastStatus = now;
        final s = await _source.status();
        if (s != status.value) {
          status.value = s;
          values.assignAll(profile.emptyValues);
        }
      }
      if (!hasGame) return;
      final reads = <MemoryBlock, Uint8List?>{};
      for (final b in profile.blocks) {
        reads[b] = await _source.read(b.start, b.length);
      }
      values.assignAll(profile.decodeAll(reads));
    } finally {
      _busy = false;
    }
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }
}
