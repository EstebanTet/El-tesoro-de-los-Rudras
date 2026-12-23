import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/app_theme.dart';

/// Face of a character, made on the device from the game's own drawings (faces.h). A touch
/// changes them all between the painted portraits and the figures of the menu.
class RudraFace extends StatefulWidget {
  const RudraFace({super.key, required this.look, required this.channel});

  final int look;
  final MethodChannel channel;

  /// Goes up when the version changes, for the other faces.
  static final _version = ValueNotifier(0);

  /// The faces already made of the version in use, to show them at once on coming back.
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
      return null; // Without a face, then.
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _load() async {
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
    final image = RudraFace._made[widget.look];
    return GestureDetector(
      onTap: _flip,
      child: Container(
        width: 76,
        height: image == null ? 114 : 76 * image.height / image.width,
        clipBehavior: Clip.antiAlias,
        decoration: Snes.panel(),
        child: image == null ? null : RawImage(image: image, fit: BoxFit.cover, filterQuality: FilterQuality.none),
      ),
    );
  }
}
