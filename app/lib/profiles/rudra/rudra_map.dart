import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_face.dart';
import 'rudra_journal.dart';
import 'rudra_pad.dart';

/// The world the emulator has seen (nativeMap): 8x8 RGBA pixels a block,
/// transparent where the player has not been.
class RudraMapData {
  RudraMapData(this.version, this.width, this.height, this.at, this.inside, this.places, this.pixels, [this.trip = 0, this.goal = Offset.zero]);

  static const block = 8;
  static const _head = 40;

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
      n(7), Offset(n(8) + 0.5, n(9) + 0.5),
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

  /// Walking to [goal]: 1, or 2 when there is no way on foot and it stops as near as it can. 0: not walking.
  final int trip;
  final Offset goal;

  Rect get whole => Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  /// The part of the picture with something drawn, with a little around; the whole when nothing is known.
  /// The one before gives its own to those that come without picture.
  late Rect seen = _seen();
  Rect _seen() {
    final p = pixels;
    var box = Rect.zero;
    if (p == null) return whole;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        // The middle of the block.
        if (p[((y * block + block ~/ 2) * width * block + x * block + block ~/ 2) * 4 + 3] == 0) continue;
        final b = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
        box = box.isEmpty ? b : box.expandToInclude(b);
      }
    }
    return box.isEmpty ? whole : box.inflate(1).intersect(whole);
  }

  Future<ui.Image> image() {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        pixels!, width * block, height * block, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }
}

/// The world on parchment, revealed zone by zone as the player travels, with the names of its
/// places, or the place the player is in, as far as it has been seen. A touch walks there.
class RudraMap extends StatefulWidget {
  const RudraMap({super.key, this.journal = const RudraJournal(), this.look = -1, this.channel = const MethodChannel('com.sebappz.dsnes/emu'), this.pad});

  final RudraPad? pad;

  final MethodChannel channel;
  final RudraJournal journal;

  /// Whose face shows where the player is.
  final int look;

  @override
  State<RudraMap> createState() => _RudraMapState();
}

class _RudraMapState extends State<RudraMap> {
  Timer? _timer;
  RudraMapData? _map;
  ui.Image? _image;
  bool _busy = false;

  /// Logical pixels a block, and what is in the middle, once the player changes them. Until then, all that has
  /// been seen, and whoever leads in the middle.
  double? _scale;
  Offset? _center;
  ui.Image? _face;
  int _look = -1;

  /// The place the player is in, instead of the world. Chosen by going in and out.
  bool _area = false;
  bool? _inside;

  void _show(bool area) {
    if (area == _area) return;
    setState(() {
      _area = area;
      _pointer = null;
      _scale = null;
      _center = null;
      _map = null;
      _image?.dispose();
      _image = null;
    });
  }

  /// The pointer of a gamepad, in blocks. It is always in the middle, unless the edge of the map is on sight.
  Offset? _pointer;
  final _node = FocusNode();

  /// Pressed with a gamepad: first it takes the pointer, then it goes where it is.
  void _press() {
    final map = _map, size = _size;
    if (map == null || size == null) return;
    if (_pointer case final at?) {
      _travel(_viewOf(map, size).point(at), size);
      return;
    }
    setState(() => _pointer = map.at ?? _viewOf(map, size).center);
    widget.pad?.steer = _steer;
  }

  void _drop() {
    widget.pad?.steer = null;
    if (mounted) setState(() => _pointer = null);
  }

  void _steer(Offset by) {
    final map = _map, size = _size, at = _pointer;
    if (map == null || size == null || at == null) return;
    final to = at + by / _viewOf(map, size).scale;
    setState(() => _center = _pointer = Offset(to.dx.clamp(0.5, map.width - 0.5), to.dy.clamp(0.5, map.height - 0.5)));
  }

  bool _leave() {
    if (_pointer == null) return false;
    _drop();
    return true;
  }

  @override
  void initState() {
    super.initState();
    widget.pad?.zoom = (by) => _zoom(by > 0 ? 1.5 : 1 / 1.5);
    _outer = widget.pad?.back;
    widget.pad?.back = () => _leave() || (_outer?.call() ?? false);
    _refresh();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _refresh());
  }

  bool Function()? _outer;

  @override
  void dispose() {
    widget.pad
      ?..zoom = null
      ..steer = null
      ..back = _outer;
    _node.dispose();
    _timer?.cancel();
    _image?.dispose();
    _face?.dispose();
    super.dispose();
  }

  Future<void> _loadFace() async {
    final look = _look = widget.look;
    final asset = RudraFace.asset(look);
    ui.Image? face;
    if (asset != null) {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 96);
      face = (await codec.getNextFrame()).image;
      codec.dispose();
    }
    if (!mounted || look != _look) return face?.dispose();
    final old = _face;
    setState(() => _face = face);
    old?.dispose();
  }

  _View _viewOf(RudraMapData map, Size size) => _View(map, size, _scale, _center, _area);

  void _zoom(double by) {
    final map = _map, size = _size;
    if (map == null || size == null) return;
    setState(() => _scale = _viewOf(map, size).scale * by);
  }

  /// Of the picture on the screen.
  Size? _size;

  /// What the fingers took hold of: the block under them, and the scale then.
  Offset _held = Offset.zero;
  double _from = 1;

  void _move(ScaleUpdateDetails d, RudraMapData map, Size size) => setState(() {
        if (d.scale != 1) _scale = _View(map, size, _from * d.scale, null, _area).scale;
        final view = _viewOf(map, size);
        _center = _View(map, size, _scale, _held - (d.localFocalPoint - view.middle) / view.scale, _area).center;
      });

  /// To the block touched, or to the place whose mark is under the finger.
  void _travel(Offset touch, Size size) {
    final map = _map;
    if (map == null) return;
    if (_area != map.inside) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('rudra_map_leave'.tr)));
      return;
    }
    final view = _viewOf(map, size);
    var to = view.block(touch);
    if (!map.whole.contains(to)) return;
    var nearest = 28.0;
    for (final at in _area ? [for (final d in widget.journal.doors) d.at] : [for (final e in widget.journal.entrances) e.at]) {
      final far = (view.point(at) - touch).distance;
      if (far < nearest) {
        nearest = far;
        to = at;
      }
    }
    widget.channel.invokeMethod<void>('travel', {'area': _area, 'x': to.dx.floor(), 'y': to.dy.floor()}).catchError((_) {});
  }

  /// What the map says now.
  String _says(RudraMapData map) {
    if (map.at == null) return 'rudra_map_lost'.tr;
    if (map.trip == 0) return 'rudra_map_touch'.tr;
    if (map.trip == 2) return 'rudra_map_near_as'.tr;
    final name = _area
        ? widget.journal.doors.where((d) => (d.at - map.goal).distance < 2).firstOrNull?.name
        : widget.journal.entrances.where((e) => (e.at - map.goal).distance < 2).firstOrNull?.name;
    return (name ?? '').isEmpty ? 'rudra_map_going'.tr : 'rudra_map_going_to'.trParams({'place': name!});
  }

  Future<void> _refresh() async {
    if (_look != widget.look) unawaited(_loadFace());
    if (_busy) return;
    _busy = true;
    try {
      final inside = widget.journal.inside;
      if (widget.journal.version > 0 && inside != _inside) {
        _inside = inside;
        _show(inside);
      }
      final area = _area;
      final map = RudraMapData.parse(await widget.channel.invokeMethod<Uint8List>(
          'map', {'version': _image == null ? 0 : _map?.version ?? 0, 'area': area}));
      if (map == null || area != _area) return;
      final image = map.pixels == null ? null : await map.image();
      if (!mounted || area != _area) return image?.dispose();
      final old = image == null ? null : _image;
      final before = _map;
      if (map.pixels == null && before != null) map.seen = before.seen;
      setState(() {
        // Through a door: what was in the middle is of the other place.
        if (before != null && (before.width != map.width || (before.at != null && map.at != null && (before.at! - map.at!).distance > 12))) _center = null;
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('rudra_map_none'.tr,
              textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
          // The world has not been seen yet, and the place has.
          if (_inside ?? false) TextButton(onPressed: () => _show(!_area), child: Text((_area ? 'rudra_world' : 'rudra_here').tr)),
        ]),
      );
    }
    final place = widget.journal.place;
    Widget mark(Widget picture, String key) => Row(mainAxisSize: MainAxisSize.min, children: [
          picture,
          const SizedBox(width: 5),
          Text(key.tr, style: t.bodySmall),
        ]);
    Widget circle(Color color, {bool full = true}) => Container(
          width: 11, height: 11,
          decoration: BoxDecoration(
              shape: BoxShape.circle, color: full ? color : Snes.bg, border: Border.all(width: full ? 1 : 2, color: full ? Colors.black : color)),
        );
    Widget button(IconData icon, String key, VoidCallback? act) => IconButton(
          onPressed: act, icon: Icon(icon, size: 28), tooltip: key.tr, color: Snes.yellow, disabledColor: Snes.muted.withValues(alpha: 0.4));
    final face = _face;
    return Column(children: [
      Row(children: [
        Expanded(
          child: Text(_area ? (place.isEmpty ? 'rudra_here'.tr : place) : 'rudra_world'.tr,
              overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(color: Snes.lavender)),
        ),
        if (_inside ?? false)
          TextButton(onPressed: () => _show(!_area), child: Text((_area ? 'rudra_world' : 'rudra_here').tr)),
      ]),
      Expanded(
        child: Row(children: [
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final size = _size = box.biggest;
              final picture = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (touch) => _travel(touch.localPosition, size),
                onScaleStart: (d) {
                  final view = _viewOf(map, size);
                  _held = view.block(d.localFocalPoint);
                  _from = view.scale;
                },
                onScaleUpdate: (d) => _move(d, map, size),
                child: ClipRect(child: CustomPaint(size: size, painter: _MapPainter(map, image, face, _viewOf(map, size), _area, widget.journal, _pointer))),
              );
              if (widget.pad == null) return picture;
              return FocusableActionDetector(
                focusNode: _node,
                onFocusChange: (on) {
                  if (!on && _pointer != null) _drop();
                },
                actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _press())},
                child: picture,
              );
            }),
          ),
          // Beside the map: over it they would hide places, and at that side a finger may be changing the screens.
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            button(Icons.add_rounded, 'rudra_map_in', () => _zoom(1.5)),
            button(Icons.remove_rounded, 'rudra_map_out', () => _zoom(1 / 1.5)),
            button(Icons.my_location_rounded, 'rudra_map_center', map.at == null || _center == null ? null : () => setState(() => _center = null)),
          ]),
        ]),
      ),
      const SizedBox(height: 6),
      Text(_says(map), textAlign: TextAlign.center, style: t.bodyMedium),
      const SizedBox(height: 4),
      Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 2, children: [
        mark(face == null ? circle(_MapPainter.red) : ClipOval(child: SizedBox(width: 16, height: 16, child: RawImage(image: face, fit: BoxFit.cover, alignment: Alignment.topCenter))), 'rudra_mark_you'),
        if (_area) ...[
          mark(circle(Snes.gold), 'rudra_mark_door'),
          mark(circle(Snes.green), 'rudra_mark_out'),
        ] else ...[
          mark(circle(Snes.gold), 'rudra_mark_been'),
          mark(circle(Snes.gold, full: false), 'rudra_mark_seen'),
        ],
        if (map.trip != 0) mark(const Icon(Icons.flag_rounded, size: 15, color: _MapPainter.red), 'rudra_mark_goal'),
      ]),
    ]);
  }
}

/// Where the map goes in a box. Without a scale, all that is known of it; without a centre, the player's place.
class _View {
  factory _View(RudraMapData map, Size size, double? scale, Offset? center, bool area) {
    final known = area ? map.seen : map.whole;
    double fit(Rect r) => math.min(size.width / r.width, size.height / r.height);
    // A big cave would be too small.
    final usual = area ? fit(known).clamp(size.shortestSide / 48, size.shortestSide / 16) : fit(known);
    final least = math.min(usual, fit(known));
    final s = (scale ?? usual).clamp(least, math.max(least, size.shortestSide / 6)).toDouble();
    // Never past the edges; what fits, in the middle.
    double at(double c, double from, double to, double box) =>
        (to - from) * s <= box ? (from + to) / 2 : c.clamp(from + box / 2 / s, to - box / 2 / s).toDouble();
    final c = center ?? map.at ?? known.center;
    return _View._(size.center(Offset.zero), Offset(at(c.dx, known.left, known.right, size.width), at(c.dy, known.top, known.bottom, size.height)), s);
  }
  _View._(this.middle, this.center, this.scale);

  final Offset middle, center;

  /// Logical pixels a block.
  final double scale;

  Offset point(Offset block) => (block - center) * scale + middle;
  Offset block(Offset point) => (point - middle) / scale + center;
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.map, this.image, this.face, this.view, this.area, this.journal, this.pointer);

  final Offset? pointer;

  final RudraMapData map;
  final ui.Image image;
  final ui.Image? face;
  final _View view;
  final bool area;
  final RudraJournal journal;

  static const red = Color(0xFFD8232A);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _parchment(canvas, size);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromPoints(view.point(Offset.zero), view.point(map.whole.bottomRight)),
      Paint()..filterQuality = view.scale >= RudraMapData.block ? FilterQuality.none : FilterQuality.medium,
    );
    void dot(Offset at, Color color, {bool full = true}) {
      canvas.drawCircle(at, 6, Paint()..color = Colors.black);
      canvas.drawCircle(at, 4.5, Paint()..color = color);
      if (!full) canvas.drawCircle(at, 2.3, Paint()..color = const Color(0xFF2B1B08));
    }

    final signs = [
      if (area)
        for (final d in journal.doors) (view.point(d.at), d.outside ? Snes.green : Snes.gold, true, d.name)
      else ...[
        // Those entered whose name is not known.
        for (final p in map.places)
          if (!journal.entrances.any((e) => (e.at - p).distance < 3)) (view.point(p), Snes.gold, true, ''),
        for (final e in journal.entrances) (view.point(e.at), Snes.gold, e.entered, e.name),
      ],
    ];
    for (final (at, color, full, _) in signs) {
      dot(at, color, full: full);
    }
    // The names, beside their marks where there is room: on the right, on the left, below or above.
    final here = map.at == null ? null : view.point(map.at!);
    final taken = [
      for (final s in signs) Rect.fromCircle(center: s.$1, radius: 6),
      if (here != null) Rect.fromCircle(center: here, radius: _face),
    ];
    for (final (at, _, _, name) in signs) {
      if (name.isEmpty || !(Offset.zero & size).contains(at)) continue;
      final text = TextPainter(
        text: TextSpan(text: name, style: const TextStyle(fontFamily: 'PixelifySans', fontSize: 13, color: Color(0xFF2B1B08), fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = text.width, h = text.height;
      final box = [
        Offset(at.dx + 9, at.dy - h / 2), Offset(at.dx - 9 - w, at.dy - h / 2), Offset(at.dx - w / 2, at.dy + 8), Offset(at.dx - w / 2, at.dy - 8 - h),
      ].map((o) => o & text.size).where((b) => (Offset.zero & size).contains(b.topLeft) && (Offset.zero & size).contains(b.bottomRight) && !taken.any(b.overlaps)).firstOrNull;
      if (box != null) {
        taken.add(box.inflate(1));
        canvas.drawRRect(RRect.fromRectAndRadius(box.inflate(2), const Radius.circular(3)), Paint()..color = const Color(0xCCE8D9B0));
        text.paint(canvas, box.topLeft);
      }
      text.dispose();
    }
    if (map.trip != 0) _flag(canvas, view.point(map.goal));
    if (here != null) _player(canvas, here);
    if (pointer case final at?) _aim(canvas, view.point(at));
  }

  static const _face = 13.0;

  void _player(Canvas canvas, Offset at) {
    final face = this.face;
    canvas.drawCircle(at, _face + 2, Paint()..color = Colors.black);
    canvas.drawCircle(at, _face + 1, Paint()..color = red);
    if (face == null) return;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: at, radius: _face - 1)));
    final side = math.min(face.width, face.height).toDouble();
    canvas.drawImageRect(face, Rect.fromLTWH((face.width - side) / 2, 0, side, side), Rect.fromCircle(center: at, radius: _face),
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  static void _aim(Canvas canvas, Offset at) {
    for (final (width, color) in const [(5.0, Colors.black), (2.5, Snes.gold)]) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color;
      canvas.drawCircle(at, 11, line);
      for (final side in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
        canvas.drawLine(at + side * 11, at + side * 18, line);
      }
    }
  }

  static void _flag(Canvas canvas, Offset at) {
    final cloth = Path()
      ..moveTo(at.dx, at.dy - 20)
      ..lineTo(at.dx + 13, at.dy - 15)
      ..lineTo(at.dx, at.dy - 10)
      ..close();
    canvas.drawLine(at, at.translate(0, -21), Paint()..strokeWidth = 4..color = Colors.black);
    canvas.drawPath(cloth, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.black);
    canvas.drawLine(at, at.translate(0, -20), Paint()..strokeWidth = 2..color = Colors.white);
    canvas.drawPath(cloth, Paint()..color = red);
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
  bool shouldRepaint(_MapPainter old) => old.image != image || old.face != face || old.map != map || old.view.scale != view.scale || old.view.center != view.center || old.area != area || old.journal != journal || old.pointer != pointer;
}
