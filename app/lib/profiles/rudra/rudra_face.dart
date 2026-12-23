import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/app_theme.dart';

/// Face of a character: the painted one that comes with the app (assets/faces, by class). A touch
/// changes them all to the figures of the game's menu, made on the device (faces.h), and back.
class RudraFace extends StatefulWidget {
  const RudraFace({super.key, required this.look, required this.channel, this.width = 88});

  static const painted = 15;

  final int look;
  final MethodChannel channel;
  final double width;

  /// Goes up when the version changes, for the other faces.
  static final _version = ValueNotifier(0);

  /// The figures already made, to show them at once on coming back. Empty with the painted ones.
  static final _made = <int, ui.Image>{};

  @override
  State<RudraFace> createState() => _RudraFaceState();
}

class _RudraFaceState extends State<RudraFace> {
  static const _wide = 128;

  @override
  void initState() {
    super.initState();
    RudraFace._version.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(RudraFace old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look) _load();
  }

  @override
  void dispose() {
    RudraFace._version.removeListener(_load);
    super.dispose();
  }

  Future<Uint8List?> _dots(bool flip) async {
    try {
      return await widget.channel.invokeMethod<Uint8List>('face', {'who': widget.look, 'flip': flip});
    } on PlatformException {
      return null; // The painted one, then.
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _load() async {
    if (mounted) setState(() {});
    final look = widget.look, version = RudraFace._version.value;
    if (RudraFace._made.containsKey(look)) return;
    final dots = await _dots(false);
    if (dots == null || dots.isEmpty || dots.length % (_wide * 4) != 0) return;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(dots, _wide, dots.length ~/ (_wide * 4), ui.PixelFormat.rgba8888, done.complete);
    final image = await done.future;
    if (version != RudraFace._version.value) return image.dispose();
    RudraFace._made[look] = image;
    if (mounted) setState(() {});
  }

  Future<void> _flip() async {
    await _dots(true);
    RudraFace._made.clear();
    RudraFace._version.value++;
  }

  @override
  Widget build(BuildContext context) {
    final figure = RudraFace._made[widget.look];
    return GestureDetector(
      onTap: _flip,
      child: Container(
        width: widget.width,
        height: widget.width * 5 / 4,
        clipBehavior: Clip.antiAlias,
        decoration: Snes.panel(),
        child: figure != null
            ? RawImage(image: figure, fit: BoxFit.contain, filterQuality: FilterQuality.none)
            : widget.look < RudraFace.painted
                ? Image.asset('assets/faces/${widget.look}.webp', fit: BoxFit.cover, filterQuality: FilterQuality.medium)
                : null,
      ),
    );
  }
}
