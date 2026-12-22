import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/app_theme.dart';

/// Face of a character, made on the device from the game's own drawings (faces.h). A touch
/// changes them all between the original dots and the redrawn version.
class RudraFace extends StatefulWidget {
  const RudraFace({super.key, required this.look, required this.channel});

  final int look;
  final MethodChannel channel;

  /// Goes up when the version changes, for the other faces.
  static final _version = ValueNotifier(0);

  @override
  State<RudraFace> createState() => _RudraFaceState();
}

class _RudraFaceState extends State<RudraFace> {
  static const _wide = 128;
  ui.Image? _image;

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
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() => _ask(false);

  Future<void> _ask(bool flip) async {
    final look = widget.look;
    Uint8List? dots;
    try {
      dots = await widget.channel.invokeMethod<Uint8List>('face', {'who': look, 'flip': flip});
    } on PlatformException {
      // Without a face, then.
    } on MissingPluginException {
      // The same.
    }
    if (flip) RudraFace._version.value++;
    ui.Image? image;
    if (dots != null && dots.isNotEmpty && dots.length % (_wide * 4) == 0) {
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(dots, _wide, dots.length ~/ (_wide * 4), ui.PixelFormat.rgba8888, done.complete);
      image = await done.future;
    }
    if (!mounted || look != widget.look) return image?.dispose();
    final old = _image;
    setState(() => _image = image);
    old?.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => _ask(true),
        child: Container(
          width: 76,
          height: _image == null ? 76 : 76 * _image!.height / _image!.width,
          clipBehavior: Clip.antiAlias,
          decoration: Snes.panel(),
          child: _image == null ? null : RawImage(image: _image, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
        ),
      );
}
