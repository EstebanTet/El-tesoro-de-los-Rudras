import 'dart:async';
import 'dart:typed_data';

import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/memory/block_planner.dart';
import '../core/memory/in_app_emu_source.dart';
import '../core/memory/memory_source.dart';
import '../core/memory/retroarch_udp_source.dart';
import 'game_profile.dart';
import 'profile_registry.dart';

/// Polls the [MemorySource] at `pollHz`: status (game detection) about once
/// per second, and every tick either the active profile's blocks or the DEV
/// hex range.
class ProfileEngine extends GetxService {
  ProfileEngine(this.registry, AppConfig config, {this.sourceFactory})
      : config = config.obs;

  final ProfileRegistry registry;
  final Rx<AppConfig> config;

  /// Swap point for another backend (future in-app core, tests).
  final MemorySource Function(AppConfig c)? sourceFactory;

  MemorySource? _source;
  Timer? _timer;
  bool _busy = false;
  DateTime _lastStatus = DateTime.fromMillisecondsSinceEpoch(0);

  final version = RxnString();
  final status = CoreStatus.unknown.obs;
  final profile = Rxn<GameProfile>();
  final values = <String, int?>{}.obs;
  final hexBytes = Rxn<Uint8List>();
  final hexStart = 0x7E0000.obs;
  final changedAt = <int, DateTime>{}.obs;
  final lastReadMs = RxnInt();
  final error = RxnString();
  final readMethod = ''.obs;
  final frozen = false.obs;

  bool get connected => version.value != null;

  SceneHold? _hold;

  /// Whether a level is played now, for the active profile's scene rule,
  /// kept for its `holdMs` after it stops holding (see [SceneHold]). Null
  /// without a profile, a scene rule or the values it needs.
  bool? inLevel() {
    final p = profile.value;
    final scene = p?.scene;
    if (p == null || scene == null) return null;
    final hold = _hold ??= SceneHold(scene.holdMs);
    return hold.apply(p.inLevel(values), DateTime.now());
  }

  /// Current backend, for DEV tools that read on demand (RAM search).
  /// Reads are serialized inside the source, so this is safe to share.
  MemorySource? get source => _source;

  /// Which DEV tool is on screen; the hex window is only polled on [DevTab.hex].
  final devTab = DevTab.hex.obs;

  @override
  void onInit() {
    super.onInit();
    hexStart.value = config.value.hexStart;
    _restart();
  }

  void applyConfig(AppConfig c) {
    final old = config.value;
    config.value = c;
    if (old.hexStart != c.hexStart) hexStart.value = c.hexStart;
    if (old.host != c.host || old.port != c.port || old.pollHz != c.pollHz) {
      _restart();
    }
  }

  /// Moves the DEV hex window (bottom screen paging buttons).
  void shiftHex(int delta) {
    final next = (hexStart.value + delta).clamp(0, 0xFFFFFF - config.value.hexLength);
    hexStart.value = next;
    hexBytes.value = null;
    changedAt.clear();
  }

  void _restart() {
    _timer?.cancel();
    _source?.dispose();
    final c = config.value;
    _source = sourceFactory?.call(c) ??
        AutoMemorySource(InAppEmuSource(), RetroArchUdpSource(host: c.host, port: c.port));
    version.value = null;
    _lastStatus = DateTime.fromMillisecondsSinceEpoch(0);
    final period = Duration(milliseconds: (1000 / c.pollHz).round());
    _timer = Timer.periodic(period, (_) => _tick());
  }

  Future<void> _tick() async {
    if (_busy) return; // previous poll still waiting on UDP
    _busy = true;
    try {
      final src = _source!;
      final now = DateTime.now();
      if (!connected || now.difference(_lastStatus) > const Duration(seconds: 1)) {
        _lastStatus = now;
        await _refreshStatus(src);
      }
      if (!connected || !status.value.hasContent || frozen.value) return;

      final sw = Stopwatch()..start();
      if (config.value.devMode || profile.value == null) {
        if (devTab.value == DevTab.hex) await _readHex(src);
      } else {
        await _readProfile(src, profile.value!);
      }
      lastReadMs.value = sw.elapsedMilliseconds;
      readMethod.value = src.readMethod;
      error.value = src.lastError;
    } finally {
      _busy = false;
    }
  }

  Future<void> _refreshStatus(MemorySource src) async {
    final v = await src.version();
    version.value = v;
    if (v == null) {
      status.value = CoreStatus.unknown;
      error.value = src.lastError;
      return;
    }
    final s = await src.status();
    if (s != status.value) {
      status.value = s;
      final p = registry.match(s);
      if (p?.id != profile.value?.id) {
        profile.value = p;
        _hold = null;
        values.assignAll(p?.emptyValues ?? const {});
      }
    }
  }

  Future<void> _readHex(MemorySource src) async {
    final start = hexStart.value;
    final data = await src.read(start, config.value.hexLength);
    if (start != hexStart.value) return; // window moved meanwhile
    final prev = hexBytes.value;
    if (data != null && prev != null) {
      final now = DateTime.now();
      final n = data.length < prev.length ? data.length : prev.length;
      for (var i = 0; i < n; i++) {
        if (data[i] != prev[i]) changedAt[i] = now;
      }
      changedAt.removeWhere((_, t) => now.difference(t) > const Duration(seconds: 2));
    }
    if (data != null) hexBytes.value = data;
  }

  Future<void> _readProfile(MemorySource src, GameProfile p) async {
    final reads = <MemoryBlock, Uint8List?>{};
    for (final b in p.blocks) {
      reads[b] = await src.read(b.start, b.length);
    }
    values.assignAll(p.decodeAll(reads));
  }

  @override
  void onClose() {
    _timer?.cancel();
    _source?.dispose();
    super.onClose();
  }
}

enum DevTab { hex, search, pinned }
