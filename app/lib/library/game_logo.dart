import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

import '../ui/app_theme.dart';

/// The game's own logo, which the emulator takes from the player's ROM the first time
/// (cpp/rudra_stage.h). Until then, or on a light background, the app's icon and its name.
class GameLogo extends StatefulWidget {
  const GameLogo({super.key});

  @override
  State<GameLogo> createState() => _GameLogoState();
}

class _GameLogoState extends State<GameLogo> {
  ui.Image? _logo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cache = await getTemporaryDirectory();
      // One for each language of the game: that of the last one played.
      final logos = <File>[];
      await for (final dir in cache.list()) {
        if (dir is! Directory || !dir.path.split('/').last.startsWith('rudra-')) continue;
        await for (final file in dir.list()) {
          if (file is File && file.path.endsWith('.logo')) logos.add(file);
        }
      }
      if (logos.isEmpty) return;
      logos.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      final logo = decodeLogo(await logos.first.readAsBytes());
      if (logo == null) return;
      ui.decodeImageFromPixels(logo.rgba, logo.width, logo.height, ui.PixelFormat.rgba8888, (image) {
        if (mounted) setState(() => _logo = image);
      });
    } catch (_) {
      // Without the file the name is shown.
    }
  }

  @override
  Widget build(BuildContext context) {
    final logo = _logo;
    if (logo != null && !Snes.light) {
      return Semantics(
        label: 'emu_start_heading'.tr,
        image: true,
        child: RawImage(image: logo, height: 200, fit: BoxFit.contain, filterQuality: FilterQuality.none),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
      Image.asset('assets/branding/logo.png', height: 112, filterQuality: FilterQuality.none),
      Text(
        'emu_start_heading'.tr,
        textAlign: TextAlign.center,
        style: TextStyle(
            fontFamily: 'TitulosPixel', fontSize: 18, height: 1.5, color: Snes.light ? Snes.text : Snes.gold),
      ),
    ]);
  }
}

/// Width and height (16 bits each) and RGBA points. The black around the letters lets the
/// background through; colours stay as they are, as the engine wants them already multiplied.
({int width, int height, Uint8List rgba})? decodeLogo(Uint8List file) {
  if (file.length < 4) return null;
  final width = file[0] | file[1] << 8, height = file[2] | file[3] << 8;
  if (width == 0 || height == 0 || file.length != 4 + width * height * 4) return null;
  final rgba = Uint8List.fromList(file.sublist(4));
  for (var i = 0; i < rgba.length; i += 4) {
    rgba[i + 3] = max(rgba[i], max(rgba[i + 1], rgba[i + 2]));
  }
  return (width: width, height: height, rgba: rgba);
}
