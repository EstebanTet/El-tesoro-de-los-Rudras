import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'smrpg_sprites.dart';

/// The party members' menu sprites and the enemies' battle sprites, read
/// from the ROM the library last
/// started (native `readRom` on `com.sebappz.dsnes/bottom`, see
/// LastGame.kt). Only the USA ROM (CRC 1B8A0625) is decoded, since the
/// sprite tables were located in that one; otherwise the panel shows names
/// alone.
class SmrpgSpriteController extends GetxService {
  SmrpgSpriteController({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/bottom');

  final MethodChannel _channel;

  static const usaCrc = 0x1B8A0625;

  /// Wait before trying again after the ROM could not be read.
  static const retry = Duration(seconds: 20);

  /// Sprite by character index (see `smrpgCharacters`).
  final party = <int, ui.Image>{}.obs;

  /// Battle sprite by monster id, decoded the first time it is asked for.
  final enemies = <int, ui.Image>{}.obs;

  /// The checked ROM, kept for the enemies (about 4 MiB).
  Uint8List? _rom;
  final _enemyPending = <int>{};

  /// Enemies asked for before the ROM was loaded, decoded once it is.
  final _enemyWanted = <int>{};

  bool _busy = false;
  DateTime? _failedAt;

  /// Loads the sprites once; call it from the panel's build.
  void ensureLoaded() {
    if (party.isNotEmpty || _busy) return;
    final failed = _failedAt;
    if (failed != null && DateTime.now().difference(failed) < retry) return;
    _busy = true;
    unawaited(_load().whenComplete(() => _busy = false));
  }

  Future<void> _load() async {
    Uint8List? rom;
    try {
      rom = await _channel.invokeMethod<Uint8List>('readRom');
    } on PlatformException {
      rom = null;
    } on MissingPluginException {
      rom = null;
    }
    if (rom == null || crc32(rom) != usaCrc) {
      _failedAt = DateTime.now();
      return;
    }
    final out = <int, ui.Image>{};
    for (var i = 0; i < smrpgPartySprites.length; i++) {
      final s = decodeSmrpgSprite(rom, smrpgPartySprites[i]);
      if (s != null) out[i] = await _image(s);
    }
    if (out.isEmpty) {
      _failedAt = DateTime.now();
      return;
    }
    _rom = rom;
    party.assignAll(out);
    for (final id in _enemyWanted) {
      ensureEnemy(id);
    }
    _enemyWanted.clear();
  }

  /// Starts decoding monster [id]'s sprite; [enemies] gets it when ready.
  void ensureEnemy(int id) {
    final rom = _rom;
    if (rom == null) {
      _enemyWanted.add(id);
      return;
    }
    if (enemies.containsKey(id) || !_enemyPending.add(id)) return;
    final s = decodeSmrpgSprite(rom, smrpgEnemySprite(id));
    if (s == null) return; // stays pending: not tried again
    unawaited(_image(s).then((image) => enemies[id] = image));
  }

  static Future<ui.Image> _image(SmrpgSpriteImage s) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      s.rgba,
      s.width,
      s.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

/// CRC-32 (IEEE), as No-Intro lists it.
int crc32(Uint8List data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
