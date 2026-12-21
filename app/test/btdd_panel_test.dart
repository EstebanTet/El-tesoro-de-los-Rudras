import 'package:dsnes/profiles/btdd/btdd_panel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Battletoads & Double Dragon values as the game's HUD shows them, measured
/// on an AYN Thor (see assets/profiles/btdd.json).
void main() {
  test('health boxes: ceil(health / 8), 6 when full', () {
    final want = {
      0x2F: 6, 0x28: 5, 0x27: 5, 0x20: 4, 0x1F: 4, 0x18: 3, 0x17: 3,
      0x10: 2, 0x0F: 2, 0x08: 1, 0x07: 1, 0x01: 1, 0x00: 0, 0xFF: 0,
    };
    want.forEach((hp, boxes) => expect(btddBoxes(hp), boxes, reason: '$hp'));
    expect(btddBoxes(null), 0);
  });

  test('score from three BCD bytes', () {
    expect(btddScore(5, 12, 34), '051234');
    expect(btddScore(0, 0, 0), '000000');
    expect(btddScore(null, 0, 0), '?');
  });

  test('level, fighters and lives', () {
    expect(btddLevel(0, 0), '1-1');
    expect(btddLevel(6, 0), '7-1');
    expect([for (var i = 0; i <= 4; i++) btddFighterName(i)], ['Zitz', 'Rash', 'Pimple', 'Billy', 'Jimmy']);
    expect(btddFighterName(6), isNull);
    expect(btddLives(3), '3');
    expect(btddLives(0xFF), '—');
  });
}
