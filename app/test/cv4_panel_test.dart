import 'package:dsnes/profiles/castlevania4/cv4_panel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Super Castlevania IV values as the game's HUD shows them, measured on an
/// AYN Thor (see assets/profiles/castlevania4.json).
void main() {
  test('score: BCD tens, nine digits', () {
    expect(cv4Score(51234), '000512340');
    expect(cv4Score(0), '000000000');
    expect(cv4Score(null), '?');
  });

  test('lives: one less than RAM', () {
    expect(cv4Lives(5), '4');
    expect(cv4Lives(11), '10');
    expect(cv4Lives(0), '0');
  });

  test('sub-weapon, shot and whip values', () {
    expect([for (var v = 0; v <= 5; v++) cv4SubweaponName(v)],
        ['—', 'Dagger', 'Axe', 'Holy Water', 'Cross', 'Stopwatch']);
    expect(cv4SubweaponName(6), '?');
    expect([cv4ShotLabel(0), cv4ShotLabel(1), cv4ShotLabel(2)], [null, 'II', 'III']);
    expect([cv4WhipName(0), cv4WhipName(1), cv4WhipName(2)],
        ['Leather', 'Chain', 'Morning Star']);
  });

  test('block from the room, as measured', () {
    final want = {
      0x00: '1', 0x07: '1', 0x08: '2', 0x0B: '2', 0x0C: '3', 0x11: '3',
      0x12: '4', 0x17: '4', 0x18: '5', 0x19: '5', 0x1A: '6', 0x22: '6',
      0x23: '7', 0x29: '7', 0x2A: '8', 0x2D: '8', 0x2E: '9', 0x36: '9',
      0x37: 'A', 0x3B: 'A', 0x3C: 'B', 0x43: 'B',
    };
    want.forEach((room, block) => expect(cv4Block(room), block, reason: '$room'));
    expect(cv4Block(0x44), '?');
    expect(cv4Block(null), '?');
  });
}
