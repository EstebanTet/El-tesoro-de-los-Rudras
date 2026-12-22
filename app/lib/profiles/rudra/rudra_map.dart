import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';

/// What the emulator has seen of the map (nativeMap): 8x8 RGBA pixels a block,
/// transparent where the player has not been.
class RudraMapData {
  const RudraMapData(this.width, this.height, this.column, this.row, this.pixels);

  static const block = 8;

  /// Null when the bytes are not a map.
  static RudraMapData? parse(Uint8List? bytes) {
    if (bytes == null || bytes.length <= 16) return null;
    final info = ByteData.sublistView(bytes);
    int at(int i) => info.getInt32(i * 4, Endian.little);
    final w = at(0), h = at(1);
    if (w <= 0 || h <= 0 || bytes.length != 16 + w * h * block * block * 4) return null;
    return RudraMapData(w, h, at(2), at(3), Uint8List.sublistView(bytes, 16));
  }

  /// In blocks.
  final int width, height;

  /// The character's block.
  final int column, row;
  final Uint8List pixels;

  Rect get _whole => Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  /// The blocks seen, with the character and one block of margin.
  Rect get seen {
    var box = Rect.fromLTWH(column.toDouble(), row.toDouble(), 1, 1);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final p = (y * block * width * block + x * block) * 4 + 3;
        if (pixels[p] != 0) box = box.expandToInclude(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1));
      }
    }
    return box.inflate(1).intersect(_whole.inflate(1));
  }

  /// The map drawn as a plan rather than as the game shows it: one flat tone a
  /// block, by how light it is, green where things grow, and ink where it changes
  /// a lot (walls, doors, bridges) and around what has been seen.
  Uint8List plan() {
    final n = width * height, stride = width * block;
    final light = Float64List(n);
    final green = List.filled(n, false), known = List.filled(n, false);
    final lights = <double>[];
    for (var i = 0; i < n; i++) {
      var r = 0, g = 0, b = 0, count = 0;
      final at = ((i ~/ width) * block * stride + (i % width) * block) * 4;
      for (var y = 0; y < block; y++) {
        for (var x = 0; x < block; x++) {
          final p = at + (y * stride + x) * 4;
          if (pixels[p + 3] == 0) continue;
          r += pixels[p];
          g += pixels[p + 1];
          b += pixels[p + 2];
          count++;
        }
      }
      if (count == 0) continue;
      known[i] = true;
      green[i] = g > r * 0.75 && b < g * 0.4;
      light[i] = (r * 0.3 + g * 0.59 + b * 0.11) / count;
      lights.add(light[i]);
    }
    final out = Uint8List(n * block * block * 4);
    if (lights.isEmpty) return out;
    lights.sort();
    final low = lights[(lights.length - 1) * 3 ~/ 100], high = lights[(lights.length - 1) * 97 ~/ 100];
    final tone = List.filled(n, 0);  // 0 to 5
    for (var i = 0; i < n; i++) {
      if (known[i]) tone[i] = ((light[i] - low) / math.max(1, high - low) * 5).round().clamp(0, 5);
    }

    void put(int p, Color c) {
      out[p] = (c.r * 255).round();
      out[p + 1] = (c.g * 255).round();
      out[p + 2] = (c.b * 255).round();
      out[p + 3] = 255;
    }

    // Whether there is a line between a block and its neighbour.
    bool line(int i, int x, int y) {
      if (x < 0 || y < 0 || x >= width || y >= height) return true;
      final j = y * width + x;
      return !known[j] || tone[i] - tone[j] >= 2;
    }

    for (var i = 0; i < n; i++) {
      if (!known[i]) continue;
      final x0 = i % width, y0 = i ~/ width;
      var c = Color.lerp(ink, _light, 0.35 + 0.13 * tone[i])!;
      if (green[i]) c = Color.lerp(c, _green, 0.55)!;
      final left = line(i, x0 - 1, y0), right = line(i, x0 + 1, y0);
      final up = line(i, x0, y0 - 1), down = line(i, x0, y0 + 1);
      for (var y = 0; y < block; y++) {
        for (var x = 0; x < block; x++) {
          final inked =
              left && x == 0 || right && x == block - 1 || up && y == 0 || down && y == block - 1;
          put(((y0 * block + y) * stride + x0 * block + x) * 4, inked ? ink : c);
        }
      }
    }
    return out;
  }

  static const ink = Color(0xFF462D16);
  static const _light = Color(0xFFECDCB0);
  static const _green = Color(0xFF7C8E48);

  Future<ui.Image> image() {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(plan(), width * block, height * block, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }
}

/// Map of the area on parchment, revealed zone by zone as the player walks. A touch changes between the
/// surroundings and everything seen.
class RudraMap extends StatefulWidget {
  const RudraMap({super.key, this.channel = const MethodChannel('com.sebappz.dsnes/emu')});

  final MethodChannel channel;

  @override
  State<RudraMap> createState() => _RudraMapState();
}

class _RudraMapState extends State<RudraMap> {
  Timer? _timer;
  RudraMapData? _map;
  Uint8List? _bytes;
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
      final bytes = await widget.channel.invokeMethod<Uint8List>('map');
      if (listEquals(bytes, _bytes)) return;
      final map = RudraMapData.parse(bytes);
      if (map == null) return;
      _bytes = bytes;
      final image = await map.image();
      if (!mounted) return image.dispose();
      final old = _image;
      setState(() {
        _map = map;
        _image = image;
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
      Text((_all ? 'rudra_map_near' : 'rudra_map_all').tr, style: t.bodySmall),
    ]);
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.map, this.image, this.all);

  final RudraMapData map;
  final ui.Image image;
  final bool all;

  /// Blocks across the shorter side when showing the surroundings.
  static const near = 24.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _parchment(canvas, size);
    final here = Offset(map.column + 0.5, map.row + 0.5);
    final Offset center;
    final double scale;  // logical pixels a block
    if (all) {
      final box = map.seen;
      center = box.center;
      scale = math.min(math.min(size.width / box.width, size.height / box.height), size.shortestSide / 20);
    } else {
      center = here;
      scale = size.shortestSide / near;
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, map.width.toDouble(), map.height.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    // Never smaller than a dot one can see.
    final r = math.max(0.5, 6 / scale);
    canvas.drawCircle(here, r + 2 / scale, Paint()..color = Colors.white);
    canvas.drawCircle(here, r, Paint()..color = const Color(0xFFD8232A));
  }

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
  bool shouldRepaint(_MapPainter old) => old.image != image || old.all != all;
}
