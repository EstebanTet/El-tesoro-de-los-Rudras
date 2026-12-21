import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../core/screen/tile_icon.dart';
import '../profiles/profile_engine.dart';

/// Draws the current profile's [TileIcon]s from the in-app emulator's video
/// RAM (`readTiles` on `com.sebappz.dsnes/emu`), so panels can show the
/// game's own icons. RetroArch gives no video RAM: then no icon is drawn and
/// widgets keep their own drawing.
class TileIconController extends GetxService {
  TileIconController(this.engine, {MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu');

  final ProfileEngine engine;
  final MethodChannel _channel;

  /// The icons change only when the game loads other tiles or palettes.
  static const period = Duration(seconds: 1);

  /// Pictures by icon id, and by `<id>:hl` for the highlighted palette.
  final images = <String, ui.Image>{}.obs;

  Timer? _timer;
  bool _busy = false;
  Worker? _profileWorker;

  /// Picture of icon [id] (null: none yet), highlighted when [on].
  ui.Image? image(String id, {bool on = false}) =>
      images[on ? '$id:hl' : id] ?? images[id];

  @override
  void onInit() {
    super.onInit();
    _profileWorker = ever(engine.profile, (_) => _update());
    _update();
  }

  void _update() {
    _timer?.cancel();
    _timer = null;
    _clear();
    if ((engine.profile.value?.tiles ?? const {}).isEmpty) return;
    _timer = Timer.periodic(period, (_) => _tick());
  }

  void _clear() {
    for (final img in images.values) {
      img.dispose();
    }
    images.clear();
  }

  Future<void> _tick() async {
    if (_busy) return;
    final icons = engine.profile.value?.tiles ?? const {};
    if (icons.isEmpty || !engine.status.value.hasContent) return;
    _busy = true;
    try {
      final values = Map.of(engine.values);
      for (final t in icons.values) {
        if (!t.active(values)) continue;
        await _read(t, t.id, t.entries);
        if (t.highlight != null) await _read(t, '${t.id}:hl', t.highlighted);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _read(TileIcon t, String key, List<int> entries) async {
    Uint8List? rgba;
    try {
      rgba = await _channel.invokeMethod<Uint8List>('readTiles', {
        'bg': t.bg,
        'bpp': t.bpp,
        'cols': t.cols,
        'entries': entries,
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
    if (rgba == null || rgba.length < t.width * t.height * 4) return;
    if (!_visible(rgba)) return; // tiles not loaded
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      t.width,
      t.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    final img = await completer.future;
    if (engine.profile.value?.tiles[t.id] == null) {
      img.dispose();
      return;
    }
    final old = images[key];
    images[key] = img;
    old?.dispose();
  }

  static bool _visible(Uint8List rgba) {
    for (var i = 3; i < rgba.length; i += 4) {
      if (rgba[i] != 0) return true;
    }
    return false;
  }

  @override
  void onClose() {
    _timer?.cancel();
    _profileWorker?.dispose();
    _clear();
    super.onClose();
  }
}
