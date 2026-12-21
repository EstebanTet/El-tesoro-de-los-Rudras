import 'dart:typed_data';

/// A rectangle of the game picture a profile shows on the bottom screen,
/// such as ISS Deluxe's radar. Coordinates are SNES base pixels (256 wide,
/// 224 high). Only the in-app emulator can provide frames.
///
/// With [fitWhite] the region is a search area: the shown picture is cropped
/// to the bounding box of its near-white pixels (e.g. a dotted white frame).
///
/// With [key] one picture is kept per value of that watch (e.g. one flag per
/// team id) and captured once, when two captures in a row are identical (no
/// sprite moving over it). [whenWatch] / [whenValues] limit capturing to
/// moments when that watch has one of those values. When [swapWatch] has any
/// [swapMask] bit set, [swapKey] is used instead of [key] (e.g. ISS Deluxe's
/// side-1 team kicking off on the right, so the left flag is side 2's).
class ScreenRegion {
  const ScreenRegion({
    required this.id,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.fitWhite = false,
    this.key,
    this.whenWatch,
    this.whenValues = const [],
    this.swapWatch,
    this.swapMask = 0,
    this.swapKey,
    this.source,
  });

  final String id;
  final int x;
  final int y;
  final int w;
  final int h;
  final bool fitWhite;
  final String? key;
  final String? whenWatch;
  final List<int> whenValues;
  final String? swapWatch;
  final int swapMask;
  final String? swapKey;
  final String? source;

  /// Whether to capture now, given the profile's current values.
  bool active(Map<String, int?> values) {
    if (whenWatch == null) return true;
    final v = values[whenWatch];
    return v != null && whenValues.contains(v);
  }

  /// Cache key for the picture, or null when [key]'s value is unknown.
  String? cacheKey(Map<String, int?> values) {
    if (key == null) return id;
    final s = swapWatch == null ? null : values[swapWatch];
    if (swapWatch != null && s == null) return null; // side unknown yet
    final k = s != null && s & swapMask != 0 ? swapKey ?? key : key;
    final v = values[k];
    return v == null ? null : '$id:$v';
  }

  factory ScreenRegion.fromJson(String id, Map<String, dynamic> j) {
    final when = j['when'] is Map ? (j['when'] as Map).cast<String, dynamic>() : null;
    final swap = j['swap'] is Map ? (j['swap'] as Map).cast<String, dynamic>() : null;
    int? hex(Object? v) => v == null
        ? null
        : int.tryParse(v.toString().replaceFirst(RegExp(r'^(0x|\$)'), ''), radix: 16);
    return ScreenRegion(
      id: id,
      x: (j['x'] as num).toInt(),
      y: (j['y'] as num).toInt(),
      w: (j['w'] as num).toInt(),
      h: (j['h'] as num).toInt(),
      fitWhite: j['fitWhite'] == true,
      key: j['key'] as String?,
      whenWatch: when?['watch'] as String?,
      whenValues: [
        for (final v in (when?['values'] as List?) ?? const [])
          if (int.tryParse(v.toString().replaceFirst(RegExp(r'^(0x|\$)'), ''), radix: 16)
              case final int n)
            n,
      ],
      swapWatch: swap?['watch'] as String?,
      swapMask: hex(swap?['mask']) ?? 0,
      swapKey: swap?['key'] as String?,
      source: j['source'] as String?,
    );
  }
}

/// Inclusive-exclusive pixel box inside a region.
class PixelBox {
  const PixelBox(this.left, this.top, this.right, this.bottom);
  final int left;
  final int top;
  final int right;
  final int bottom;
  int get width => right - left;
  int get height => bottom - top;

  @override
  bool operator ==(Object other) =>
      other is PixelBox &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'PixelBox($left, $top, $right, $bottom)';
}

/// Pure helpers on RGBA pixel data (4 bytes per pixel, row-major).
class ScreenPixels {
  ScreenPixels._();

  /// Bounding box of pixels whose R, G and B are all >= [threshold], or null
  /// when fewer than [minPixels] such pixels exist, the box is smaller than
  /// [minW] x [minH], or its four edges are not each at least [edgeDensity]
  /// white (a drawn frame, even dotted; white text or sprites are not).
  static PixelBox? whiteBox(
    Uint8List rgba,
    int w,
    int h, {
    int threshold = 0xD0,
    int minPixels = 40,
    int minW = 40,
    int minH = 24,
    double edgeDensity = 0.3,
  }) {
    bool white(int x, int y) {
      final i = (y * w + x) * 4;
      return rgba[i] >= threshold && rgba[i + 1] >= threshold && rgba[i + 2] >= threshold;
    }

    if (rgba.length < w * h * 4) return null;
    var left = w, top = h, right = -1, bottom = -1, count = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (white(x, y)) {
          count++;
          if (x < left) left = x;
          if (x > right) right = x;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
    }
    if (count < minPixels) return null;
    final box = PixelBox(left, top, right + 1, bottom + 1);
    if (box.width < minW || box.height < minH) return null;
    double row(int y) {
      var n = 0;
      for (var x = box.left; x < box.right; x++) {
        if (white(x, y)) n++;
      }
      return n / box.width;
    }

    double column(int x) {
      var n = 0;
      for (var y = box.top; y < box.bottom; y++) {
        if (white(x, y)) n++;
      }
      return n / box.height;
    }

    if (row(box.top) < edgeDensity ||
        row(box.bottom - 1) < edgeDensity ||
        column(box.left) < edgeDensity ||
        column(box.right - 1) < edgeDensity) {
      return null;
    }
    return box;
  }

  /// True when [a] and [b] hold the same bytes.
  static bool same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Copies [box] out of an RGBA image [w] pixels wide.
  static Uint8List crop(Uint8List rgba, int w, PixelBox box) {
    final out = Uint8List(box.width * box.height * 4);
    for (var y = 0; y < box.height; y++) {
      final src = ((box.top + y) * w + box.left) * 4;
      out.setRange(y * box.width * 4, (y + 1) * box.width * 4, rgba, src);
    }
    return out;
  }
}
