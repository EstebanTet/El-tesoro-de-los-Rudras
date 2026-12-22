import 'dart:typed_data';

import 'package:dsnes/library/game_logo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('black is see-through and colours stay', () {
    final logo = decodeLogo(Uint8List.fromList([2, 0, 1, 0, 0, 0, 0, 255, 222, 0, 49, 255]))!;
    expect((logo.width, logo.height), (2, 1));
    expect(logo.rgba, [0, 0, 0, 0, 222, 0, 49, 222]);
  });

  test('a cut file is no logo', () {
    expect(decodeLogo(Uint8List.fromList([2, 0, 1, 0, 0])), isNull);
  });
}
