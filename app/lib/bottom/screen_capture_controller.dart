import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../core/screen/screen_region.dart';
import '../profiles/profile_engine.dart';

/// Copies the current profile's [ScreenRegion]s out of the in-app emulator's
/// picture (`readFrame` on `com.sebappz.dsnes/emu`), for widgets such as
/// ISS Deluxe's team flags or SMK's item box. The picture is the
/// game's own, with any HUD the advanced view hides on the top screen. RetroArch gives no frames, so with it nothing is
/// captured and widgets fall back to their own drawing.
class ScreenCaptureController extends GetxService {
  ScreenCaptureController(this.engine, {MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu');

  final ProfileEngine engine;
  final MethodChannel _channel;

  static const period = Duration(milliseconds: 100);

  /// Pictures by [ScreenRegion.cacheKey].
  final images = <String, ui.Image>{}.obs;

  /// Last raw capture per cache key, to tell a still picture from a sprite
  /// passing over it.
  final _previous = <String, Uint8List>{};

  Timer? _timer;
  bool _busy = false;
  Worker? _profileWorker;

  /// Picture of region [id] for the current values (null: none yet).
  ui.Image? image(String id, Map<String, int?> values) {
    final r = engine.profile.value?.screen[id];
    final k = r?.cacheKey(values);
    return k == null ? null : images[k];
  }

  @override
  void onInit() {
    super.onInit();
    _profileWorker = ever(engine.profile, (_) => _update());
    _update();
  }

  void _update() {
    final regions = engine.profile.value?.screen ?? const {};
    _timer?.cancel();
    _timer = null;
    _clear();
    if (regions.isEmpty) return;
    _timer = Timer.periodic(period, (_) => _tick());
  }

  void _clear() {
    for (final img in images.values) {
      img.dispose();
    }
    images.clear();
    _previous.clear();
  }

  Future<void> _tick() async {
    if (_busy) return;
    final regions = engine.profile.value?.screen ?? const {};
    if (regions.isEmpty || !engine.status.value.hasContent) return;
    _busy = true;
    try {
      final values = Map.of(engine.values);
      for (final r in regions.values) {
        if (!r.active(values)) continue;
        final k = r.cacheKey(values);
        if (k == null) continue;
        // Keyed pictures (one per team) are taken once.
        if (r.key != null && images.containsKey(k)) continue;
        await _capture(r, k);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _capture(ScreenRegion r, String k) async {
    Uint8List? rgba;
    try {
      rgba = await _channel.invokeMethod<Uint8List>(
          'readFrame', {'x': r.x, 'y': r.y, 'w': r.w, 'h': r.h});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
    if (rgba == null || rgba.length < r.w * r.h * 4) return;
    var w = r.w, h = r.h;
    if (r.fitWhite) {
      final box = ScreenPixels.whiteBox(rgba, r.w, r.h);
      if (box == null) return;
      rgba = ScreenPixels.crop(rgba, r.w, box);
      w = box.width;
      h = box.height;
    }
    if (r.key != null) {
      final prev = _previous[k];
      _previous[k] = rgba;
      if (prev == null || !ScreenPixels.same(prev, rgba)) return;
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, completer.complete);
    final img = await completer.future;
    if (engine.profile.value?.screen[r.id] == null) {
      img.dispose();
      return;
    }
    final old = images[k];
    images[k] = img;
    old?.dispose();
  }

  @override
  void onClose() {
    _timer?.cancel();
    _profileWorker?.dispose();
    _clear();
    super.onClose();
  }
}
