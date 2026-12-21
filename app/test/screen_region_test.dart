import 'dart:typed_data';

import 'package:dsnes/core/screen/screen_region.dart';
import 'package:flutter_test/flutter_test.dart';

/// Green w x h picture; [white] pixels set to white.
Uint8List picture(int w, int h, Iterable<(int, int)> white) {
  final d = Uint8List(w * h * 4);
  for (var i = 0; i < w * h; i++) {
    d.setRange(i * 4, i * 4 + 4, const [0x30, 0xB0, 0x30, 0xFF]);
  }
  for (final (x, y) in white) {
    d.setRange((y * w + x) * 4, (y * w + x) * 4 + 4, const [0xFF, 0xFF, 0xFF, 0xFF]);
  }
  return d;
}

/// Dotted rectangle outline, every other pixel.
Iterable<(int, int)> dottedFrame(int l, int t, int r, int b) sync* {
  for (var x = l; x < r; x += 2) {
    yield (x, t);
    yield (x, b - 1);
  }
  for (var y = t; y < b; y += 2) {
    yield (l, y);
    yield (r - 1, y);
  }
}

void main() {
  test('finds a dotted white frame', () {
    final img = picture(96, 66, dottedFrame(10, 11, 91, 61));
    expect(ScreenPixels.whiteBox(img, 96, 66), const PixelBox(10, 11, 91, 61));
  });

  test('ignores white text that is not a frame', () {
    final text = [
      for (var x = 5; x < 60; x++)
        for (var y = 20; y < 50; y++)
          if ((x * 7 + y * 3) % 5 == 0) (x, y),
    ];
    expect(ScreenPixels.whiteBox(picture(96, 66, text), 96, 66), isNull);
  });

  test('null without white pixels', () {
    expect(ScreenPixels.whiteBox(picture(96, 66, const []), 96, 66), isNull);
  });

  test('crop copies the box', () {
    final img = picture(4, 4, const [(2, 1)]);
    final out = ScreenPixels.crop(img, 4, const PixelBox(1, 1, 3, 3));
    expect(out.length, 2 * 2 * 4);
    expect(out.sublist(4, 8), [0xFF, 0xFF, 0xFF, 0xFF]); // (2,1) is (1,0)
    expect(out.sublist(0, 4), [0x30, 0xB0, 0x30, 0xFF]);
  });

  test('parses a region', () {
    final r = ScreenRegion.fromJson(
        'radar', {'x': 76, 'y': 156, 'w': 96, 'h': 66, 'fitWhite': true});
    expect((r.x, r.y, r.w, r.h, r.fitWhite), (76, 156, 96, 66, true));
  });

  test('keyed region follows the side swap', () {
    final r = ScreenRegion.fromJson('flag_home', {
      'x': 12, 'y': 8, 'w': 24, 'h': 16,
      'key': 'home_team',
      'swap': {'watch': 'home_side', 'mask': '80', 'key': 'away_team'},
    });
    expect(r.cacheKey({'home_team': 4, 'away_team': 9, 'home_side': 0}), 'flag_home:4');
    expect(r.cacheKey({'home_team': 4, 'away_team': 9, 'home_side': 0x80}), 'flag_home:9');
    expect(r.cacheKey({'home_team': 4, 'away_team': 9}), isNull); // side unknown
  });
}
