import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';

/// The world the emulator has seen (nativeMap): 8x8 RGBA pixels a block,
/// transparent where the player has not been.
class RudraMapData {
  const RudraMapData(this.version, this.width, this.height, this.at, this.inside, this.places, this.pixels);

  static const block = 8;
  static const _head = 28;

  /// Null when the bytes are not a map.
  static RudraMapData? parse(Uint8List? bytes) {
    if (bytes == null || bytes.length < _head) return null;
    final info = ByteData.sublistView(bytes);
    int n(int i) => info.getInt32(i * 4, Endian.little);
    final w = n(1), h = n(2), places = n(6);
    final from = _head + places * 2;
    if (w <= 0 || h <= 0 || places < 0 || bytes.length < from) return null;
    final size = bytes.length - from;
    if (size != 0 && size != w * h * block * block * 4) return null;
    return RudraMapData(
      n(0), w, h,
      n(3) < 0 ? null : Offset(n(3) + 0.5, n(4) + 0.5),
      n(5) != 0,
      [for (var i = 0; i < places; i++) Offset(bytes[_head + i * 2] + 0.5, bytes[_head + i * 2 + 1] + 0.5)],
      size == 0 ? null : Uint8List.sublistView(bytes, from),
    );
  }

  /// Of the picture.
  final int version;

  /// In blocks.
  final int width, height;

  /// The character, or the place entered; null when not known.
  final Offset? at;
  final bool inside;

  /// Towns, caves... entered so far.
  final List<Offset> places;

  /// Null when it is the picture of the version asked with.
  final Uint8List? pixels;

  Rect get whole => Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  Future<ui.Image> image() {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        pixels!, width * block, height * block, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }
}

/// The world on parchment, revealed zone by zone as the player travels. A touch
/// changes between all of it and the surroundings.
class RudraMap extends StatefulWidget {
  const RudraMap({super.key, this.channel = const MethodChannel('com.sebappz.dsnes/emu')});

  final MethodChannel channel;

  @override
  State<RudraMap> createState() => _RudraMapState();
}

class _RudraMapState extends State<RudraMap> {
  Timer? _timer;
  RudraMapData? _map;
  ui.Image? _image;
  bool _busy = false;
  bool _all = true;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final map = RudraMapData.parse(await widget.channel
          .invokeMethod<Uint8List>('map', {'version': _image == null ? 0 : _map?.version ?? 0}));
      if (map == null) return;
      final image = map.pixels == null ? null : await map.image();
      if (!mounted) return image?.dispose();
      final old = image == null ? null : _image;
      setState(() {
        _map = map;
        _image = image ?? _image;
      });
      old?.dispose();
    } on MissingPluginException {
      _timer?.cancel();  // not in the built-in emulator's app (tests)
    } on PlatformException {
      // Asked again in half a second.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final map = _map, image = _image;
    if (map == null || image == null) {
      return Center(
        child: Text('rudra_map_none'.tr,
            textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    return Column(children: [
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _all = !_all),
          child: ClipRect(
            child: CustomPaint(size: Size.infinite, painter: _MapPainter(map, image, _all)),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text((map.at == null ? 'rudra_map_lost' : _all ? 'rudra_map_near' : 'rudra_map_all').tr, style: t.bodySmall),
    ]);
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.map, this.image, this.all);

  final RudraMapData map;
  final ui.Image image;
  final bool all;

  /// Blocks across the shorter side when showing the surroundings.
  static const near = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _parchment(canvas, size);
    final here = map.at;
    final close = !all && here != null;
    final center = close ? here : map.whole.center;
    final scale = size.shortestSide / (close ? near : map.height);  // logical pixels a block
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      map.whole,
      Paint()..filterQuality = FilterQuality.medium,
    );
    void dot(Offset at, double radius, Color color) {
      canvas.drawCircle(at, (radius + 1.5) / scale, Paint()..color = Colors.black);
      canvas.drawCircle(at, radius / scale, Paint()..color = color);
    }

    for (final p in map.places) {
      dot(p, 3.5, Snes.gold);
    }
    if (here == null) return;
    if (map.inside) {
      canvas.drawCircle(
        here,
        10 / scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / scale
          ..color = _red,
      );
    } else {
      dot(here, 5.5, _red);
    }
  }

  static const _red = Color(0xFFD8232A);

  /// Old paper, darker towards the edges, with some fibres.
  static void _parchment(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas.drawRect(
      whole,
      Paint()
        ..shader = ui.Gradient.radial(
          whole.center,
          size.longestSide * 0.62,
          const [Color(0xFFD9C79B), Color(0xFFC6AE79), Color(0xFF8A6D3F)],
          const [0, 0.65, 1],
        ),
    );
    final random = math.Random(7);
    final fibre = Paint()
      ..color = const Color(0x1F5A4220)
      ..strokeWidth = 1;
    for (var i = 0; i < 260; i++) {
      final at = Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
      canvas.drawLine(at, at + Offset(random.nextDouble() * 22 - 11, random.nextDouble() * 6 - 3), fibre);
    }
    canvas.drawRect(
      whole.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF5A4220),
    );
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.image != image || old.map != map || old.all != all;
}
