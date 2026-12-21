import 'package:dsnes/profiles/common/dkc_game.dart';
import 'package:dsnes/profiles/common/dkc_progress.dart';
import 'package:dsnes/profiles/dkc1/dkc1_panel.dart';
import 'package:dsnes/profiles/dkc2/dkc2_panel.dart';
import 'package:dsnes/profiles/dkc3/dkc3_panel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('KONG bits in K/O/N/G order', () {
    expect(dkcKongBits(0x05), 0x05);
    expect(dkcKongBits(null), isNull);
    // DKC1: K is 0x08 ... G is 0x01, 0x10 = all four.
    expect(const Dkc1Game().kong({'kong_letters': 0x08}), 0x01);
    expect(const Dkc1Game().kong({'kong_letters': 0x01}), 0x08);
    expect(const Dkc1Game().kong({'kong_letters': 0x10}), 0x0F);
    expect(dkcKongCount(0x0F), 4);
    expect(dkcKongCount(0x05), 2);
  });

  test('DKC3 screen transitions keep the previous view', () {
    const g = Dkc3Game();
    expect(g.inLevel({'game_mode_bank': 0xB3}), isTrue);
    expect(g.inLevel({'game_mode_bank': 0xB4}), isFalse);
    // e.g. the fade after a bonus room
    expect(g.inLevel({'game_mode_bank': 0xB5}), isNull);
    expect(g.inLevel({}), isNull);
  });

  test('DKC1 and DKC2 scenes', () {
    expect(const Dkc1Game().inLevel({'entrance_id': 0xE6}), isFalse);
    expect(const Dkc1Game().inLevel({'entrance_id': 0x16}), isTrue);
    expect(const Dkc2Game().inLevel({'nmi_pointer': 0x8CE9}), isFalse);
    expect(const Dkc2Game().inLevel({'nmi_pointer': 0x1234}), isTrue);
    expect(const Dkc2Game().inLevel({}), isNull);
  });

  test('recorded KONG letters only for levels the loaded save has not lost', () {
    // Taken in a run that was never saved: the save reloads the level uncleared.
    expect(const DkcLevelInfo(name: 'Pirate Panic', cleared: false, kong: 0x0F).savedKong, isNull);
    expect(const DkcLevelInfo(name: 'Pirate Panic', cleared: true, kong: 0x0F).savedKong, 0x0F);
    // Flags not read yet: keep the record.
    expect(const DkcLevelInfo(name: 'Pirate Panic', kong: 0x05).savedKong, 0x05);
  });
}
