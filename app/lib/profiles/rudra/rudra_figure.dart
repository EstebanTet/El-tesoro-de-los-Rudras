import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/app_theme.dart';

/// Someone as the game draws them in the battle, friend or enemy, made on the device (fighter_art.h).
class RudraFigure extends StatefulWidget {
  const RudraFigure({super.key, required this.number, required this.channel, this.width = 48});

  /// Each drawing has its own, and it does not change.
  final int number;
  final MethodChannel channel;
  final double width;

  @override
  State<RudraFigure> createState() => _RudraFigureState();
}

class _RudraFigureState extends State<RudraFigure> {
  /// Those of the last battle, by their number.
  static final _made = <int, ui.Image>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RudraFigure old) {
    super.didUpdateWidget(old);
    if (old.number != widget.number) _load();
  }

  Future<void> _load() async {
    final number = widget.number;
    if (_made.containsKey(number)) return;
    Uint8List? dots;
    try {
      dots = await widget.channel.invokeMethod<Uint8List>('fighterArt', {'number': number});
    } on PlatformException {
      return; // Without it, then.
    } on MissingPluginException {
      return;
    }
    if (dots == null || dots.length < 8) return;
    final w = dots[0] | dots[1] << 8, h = dots[2] | dots[3] << 8;
    if (dots.length != 4 + w * h * 4) return;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(Uint8List.sublistView(dots, 4), w, h, ui.PixelFormat.rgba8888, done.complete);
    final image = await done.future;
    if (_made.length > 16) _made.clear(); // let go, not disposed: one may still be on screen
    _made[number] = image;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final image = _made[widget.number];
    return Container(
      width: widget.width,
      height: widget.width * 5 / 4, // as the faces of the party
      padding: const EdgeInsets.all(3),
      decoration: Snes.panel(),
      child: image == null ? null : RawImage(image: image, fit: BoxFit.contain, filterQuality: FilterQuality.none),
    );
  }
}
