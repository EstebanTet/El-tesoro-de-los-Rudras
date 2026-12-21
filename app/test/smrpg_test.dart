import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'dart:typed_data';

import 'package:dsnes/profiles/smrpg/smrpg_game.dart';
import 'package:dsnes/profiles/smrpg/smrpg_hp_delay.dart';
import 'package:dsnes/profiles/smrpg/smrpg_item_use.dart';
import 'package:dsnes/profiles/smrpg/smrpg_items.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Values measured on an AYN Thor (new game, first Goomba battle).
Map<String, int?> _field() => {
  'battle': 0,
  'coins': 0,
  'frog_coins': 0,
  'fp': 7,
  'fp_max': 10,
  'char_level.0': 1,
  'char_hp.0': 17,
  'char_hp_max.0': 20,
  'char_speed.0': 20,
  'char_attack.0': 20,
  'char_defense.0': 0,
  'char_mag_attack.0': 10,
  'char_mag_defense.0': 2,
  'char_exp.0': 2,
  'char_level.1': 9,
  'char_hp_max.1': 50,
  'char_speed.1': 24,
};

Map<String, int?> _battle() => {
  ..._field(),
  'battle': 1,
  'party_slot.0': 0x00,
  'party_level.0': 1,
  'party_hp.0': 17,
  'party_hp_max.0': 20,
  'party_speed.0': 20,
  'party_slot.1': 0x80,
  'party_slot.2': 0x80,
  'enemy_slot.0': 0xC0, // defeated Goomba
  'enemy_hp.0': 0,
  'enemy_hp_max.0': 16,
  'enemy_slot.1': 0x00,
  'enemy_hp.1': 16,
  'enemy_hp_max.1': 16,
  'enemy_slot.2': 0x80, // empty, stale values
  'enemy_hp.2': 0,
  'enemy_hp_max.2': 16,
  'enemy_slot.3': 0x80,
  'enemy_hp.3': 10,
  'enemy_hp_max.3': 10,
};

void main() {
  // Loaded once, outside the widget tests' fake clock: a large profile is
  // decoded on another isolate, which a second fake-clock load never awaits.
  late ProfileRegistry registry;
  setUpAll(() async => registry = await ProfileRegistry.load());

  test('party from the battle slots, kept on the field', () {
    final s = SmrpgState({
      ..._field(),
      'party_slot.0': 0x00,
      'party_member.0': 0, // character 0
      'party_slot.1': 0x00,
      'party_member.1': 4, // Mallow
      'party_slot.2': 0x80, // empty
      'party_member.2': 0xFF,
    });
    expect(s.party.map((c) => c.name), [smrpgCharacters[0], 'Mallow']);
  });

  test('party from the game list, not the slots left by the title demo', () {
    // Measured: a new game after the title demo ran.
    final demo = {
      ..._field(),
      'party_slot.0': 0x00,
      'party_member.0': 3,
      'party_slot.1': 0x00,
      'party_member.1': 4,
      'party_slot.2': 0x00,
      'party_member.2': 0,
      'party_order.0': 0,
      'party_order.1': 4,
      'party_order.2': 3,
      'party_order.3': 0,
      'party_order.4': 0,
    };
    List<int> party(int? count) =>
        [for (final c in SmrpgState({...demo, 'party_count': count}).party) c.index];
    expect(party(1), [0]);
    expect(party(2), [0, 4]);
    expect(party(3), [0, 4, 3]);
    // Five have joined: only the first three are active.
    expect(
      SmrpgState({
        ...demo,
        'party_count': 5,
        'party_order.1': 1,
        'party_order.2': 2,
        'party_order.3': 3,
        'party_order.4': 4,
      }).party.map((c) => c.index),
      [0, 2, 1],
    );
    // Not readable (RetroArch) or junk: the battle slots.
    expect(party(null), [0, 4, 3]);
    expect(party(0xC9), [0, 4, 3]);
  });

  test('battle FP from the battle copy, checked against the max', () {
    expect(SmrpgState({..._battle(), 'battle_fp': 4}).battleFp, 4);
    // Above the max FP (10): not the FP count, hidden.
    expect(SmrpgState({..._battle(), 'battle_fp': 0x56}).battleFp, isNull);
    // Outside battle the field FP is the live one.
    expect(SmrpgState({..._field(), 'battle_fp': 4}).battleFp, isNull);
  });

  test('a party member who is down stays in battle and on the field', () {
    final s = SmrpgState({
      ..._battle(),
      'party_slot.0': 0xC0, // down
      'party_member.0': 4,
      'party_hp.0': 0,
      'party_hp_max.0': 20,
      'party_slot.1': 0x00,
      'party_member.1': 0,
      'party_hp.1': 15,
      'party_hp_max.1': 28,
    });
    expect(s.battleParty.map((f) => (f.character, f.hp, f.defeated)), [
      (4, 0, true),
      (0, 15, false),
    ]);
    expect(s.party.map((c) => c.index), [0, 4]);
  });

  test('party status from the status bits, none when down', () {
    // 08h after Howl (Fear) on the Thor; 02h | 04h = asleep and poisoned.
    final fear = SmrpgState({..._battle(), 'party_status.0': 0x08});
    expect(fear.battleParty.single.status, [SmrpgStatus.fear]);
    final two = SmrpgState({..._battle(), 'party_status.0': 0x06});
    expect(two.battleParty.single.status, [
      SmrpgStatus.sleep,
      SmrpgStatus.poison,
    ]);
    final down = SmrpgState({
      ..._battle(),
      'party_hp.0': 0,
      'party_status.0': 0x08,
    });
    expect(down.battleParty.single.status, isEmpty);
    expect(smrpgStatuses(null), isEmpty);
  });

  test('field party order stays put when the game reorders the slots', () {
    // After a battle the slots keep the HUD order (Mallow first); the menu
    // writes character 0 first. Both show character 0, then Mallow.
    final afterBattle = SmrpgState({
      ..._field(),
      'party_slot.0': 0x00,
      'party_member.0': 4,
      'party_slot.1': 0x00,
      'party_member.1': 0,
      'party_slot.2': 0x80,
      'party_member.2': 0xFF,
    });
    expect(afterBattle.party.map((c) => c.name), [
      smrpgCharacters[0],
      'Mallow',
    ]);
  });

  test('field: resources and character 0', () {
    final s = SmrpgState(_field());
    expect(s.inBattle, isFalse);
    expect(s.fp, 7);
    final m = s.party.single;
    expect(m.name, smrpgCharacters[0]);
    expect([m.level, m.hp, m.hpMax, m.exp], [1, 17, 20, 2]);
    expect(
      [m.speed, m.attack, m.defense, m.magAttack, m.magDefense],
      [20, 20, 0, 10, 2],
    );
  });

  test('battle: party member found by its record, enemies by slot flag', () {
    final s = SmrpgState(_battle());
    expect(s.inBattle, isTrue);
    final p = s.battleParty.single;
    expect([p.character, p.hp, p.hpMax], [0, 17, 20]);
    final e = s.enemies;
    expect(e.map((f) => f.slot), [0, 1]);
    expect(e[0].defeated, isTrue);
    expect([e[1].hp, e[1].hpMax, e[1].defeated], [16, 16, false]);
  });

  test('battle: enemy names, stats and rewards', () {
    final s = SmrpgState({
      ..._battle(),
      'enemy_id.0': 6, // Goomba
      'enemy_id.1': 1, // Spikey
      'enemy_attack.1': 6,
      'enemy_defense.1': 11,
    });
    final e = s.enemies;
    expect(e[0].enemy?.name, 'Goomba');
    expect(e[1].enemy?.name, 'Spikey');
    expect([e[1].attack, e[1].defense], [6, 11]);
    expect(e[1].enemy?.item, 99); // Honey Syrup
    expect(s.battleCoins, 2);
  });

  test('equipment and inventories by item name, duplicates merged', () {
    final s = SmrpgState({
      ..._field(),
      'char_weapon.1': 0x11,
      'char_armor.1': 0x31,
      'char_accessory.1': 0xFF,
      'items.0': 96,
      'items.1': 96,
      'items.2': 0xFF,
      'items.3': 99,
      'key_items.0': 145,
    });
    final t = s.character(1);
    expect(
      [t.weapon, t.armor, t.accessory],
      ['Slap Glove', 'Polka Dress', null],
    );
    expect(s.items, [('Mushroom', 2), ('Honey Syrup', 1)]);
    expect(s.keyItems, [('Mystery Egg', 1)]);
    expect(s.equipment, isEmpty);
  });

  test('unequipped gear by slot, with who can wear it', () {
    final s = SmrpgState({
      'equipment.0': 5, // Hammer
      'equipment.1': 70, // Lazy Shell (armor)
      'equipment.2': 0xFF,
      'equipment.3': 70,
      'equipment.4': 74, // Zoom Shoes
    });
    expect(s.gear[SmrpgGearSlot.weapon], [(5, 'Hammer', 1)]);
    expect(s.gear[SmrpgGearSlot.armor], [(70, 'Lazy Shell', 2)]);
    expect(s.gear[SmrpgGearSlot.accessory], [(74, 'Zoom Shoes', 1)]);
    expect(smrpgGear[5]!.wearers, [0]);
    expect(smrpgGear[74]!.wearers, [0, 1, 2, 3, 4]);
    // Every named weapon, armor and accessory has a slot.
    for (final id in smrpgItemNames.keys.where((id) => id <= 94)) {
      expect(smrpgGear.containsKey(id), isTrue, reason: '$id');
    }
  });

  test('box art until a save is played', () {
    final p = registry.profiles.firstWhere((p) => p.id == 'smrpg');
    Map<String, int?> v(
      int level,
      int music, {
      int hp = 20,
      int max = 20,
      int fp = 10,
      int fpMax = 10,
    }) => {
      'char_level.0': level,
      'music': music,
      'char_hp.0': hp,
      'char_hp_max.0': max,
      'fp': fp,
      'fp_max': fpMax,
    };
    // Junk WRAM seen on the Thor before a save is loaded.
    expect(
      p.inLevel(v(0x56, 0x1D, hp: 0x5656, max: 0x5656, fp: 0x56, fpMax: 0x56)),
      isFalse,
    );
    expect(
      p.inLevel(v(0x12, 0xFF, hp: 0x1232, max: 0x1232, fp: 0x32, fpMax: 0x12)),
      isFalse,
    );
    // Title screen: character 0's starting stats, music 36h.
    expect(p.inLevel(v(1, 0x36)), isFalse);
    // A save loaded, back on the save file screen.
    expect(p.inLevel(v(3, 0x1D)), isFalse);
    // Playing.
    expect(p.inLevel(v(2, 0x05, hp: 17, max: 28, fp: 11, fpMax: 15)), isTrue);
    expect(p.inLevel(v(30, 0x05, hp: 0, max: 200, fp: 0, fpMax: 99)), isTrue);
  });

  testWidgets('battle HP changes wait for the attack animation', (
    tester,
  ) async {
    final d = SmrpgHpDelay(delay: const Duration(seconds: 2));
    expect(d.hp('enemy.0', 16, 16), 16); // first value: at once
    expect(d.hp('enemy.0', 9, 16), 16); // damage written before the hit
    await tester.pump(const Duration(milliseconds: 1500));
    expect(d.hp('enemy.0', 9, 16), 16);
    await tester.pump(const Duration(milliseconds: 600));
    expect(d.tick.value, 1);
    expect(d.hp('enemy.0', 9, 16), 9);
    // Another enemy in the same slot (new battle): at once.
    expect(d.hp('enemy.0', 20, 20), 20);
    d.reset();
    expect(d.hp('enemy.0', 5, 16), 5);
  });

  group('using items', () {
    // WRAM block $7FF800-$7FF8B4 as measured: character 0 17/20 HP, FP 11/11,
    // items 5 Mushroom, Honey Syrup, Flower Tab.
    Uint8List block({int fp = 11, int hp = 17}) {
      final b = Uint8List(SmrpgBlock.length);
      b[0x01] = hp;
      b[0x03] = 20;
      for (var i = 0; i < 29; i++) {
        b[0x82 + i] = 0xFF;
      }
      [
        96,
        96,
        96,
        96,
        96,
        99,
        115,
      ].asMap().forEach((i, id) => b[0x82 + i] = id);
      b[0xB1] = fp;
      b[0xB2] = 11;
      return b;
    }

    test('groups', () {
      expect(smrpgItemEffect(96).group, SmrpgItemGroup.hp);
      expect(smrpgItemEffect(99).group, SmrpgItemGroup.fp);
      expect(smrpgItemEffect(102).group, SmrpgItemGroup.revive);
      expect(smrpgItemEffect(113).group, SmrpgItemGroup.attack);
      expect(smrpgItemEffect(124).group, SmrpgItemGroup.other);
      final s = SmrpgState({
        for (final (i, id) in [96, 96, 99, 113, 0xFF].indexed) 'items.$i': id,
      });
      expect(s.itemGroups[SmrpgItemGroup.hp], [(96, 'Mushroom', 2)]);
      expect(s.itemGroups[SmrpgItemGroup.attack], [(113, 'Fire Bomb', 1)]);
    });

    test('a Mushroom heals character 0 up to max HP and leaves the list', () {
      final p = smrpgUseItem(block(), 96, [0])!;
      expect(p[0].offset, 0x1F801);
      expect(p[0].bytes, [20, 0]); // 17 + 30, capped at 20
      expect(p[1].offset, 0x1F882);
      expect(p[1].bytes.take(8), [96, 96, 96, 96, 99, 115, 0xFF, 0xFF]);
      expect(p[1].bytes.length, 29);
    });

    test('Honey Syrup restores FP, capped', () {
      final p = smrpgUseItem(block(fp: 4), 99, [0])!;
      expect(p[0].offset, 0x1F8B1);
      expect(p[0].bytes, [11]);
      expect(p[1].bytes.take(6), [96, 96, 96, 96, 96, 115]);
    });

    test(
      'no effect: full HP or FP, missing item, battle-only or unsure items',
      () {
        expect(smrpgUseItem(block(hp: 20), 96, [0]), isNull);
        expect(smrpgUseItem(block(), 99, [0]), isNull);
        expect(smrpgUseItem(block(), 97, [0]), isNull); // none in the list
        expect(smrpgUseItem(block(hp: 0), 96, [0]), isNull); // downed
      },
    );
  });

  for (final size in const [Size(1240, 1080), Size(1080, 1240)]) {
    testWidgets(
      'panel renders on the field and in battle in all languages $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 369 / 160; // Thor lower screen
        addTearDown(tester.view.reset);
        final profile = registry.profiles.firstWhere((p) => p.id == 'smrpg');
        final full = {
          ..._battle(),
          for (var i = 0; i < 8; i++) ...{
            'enemy_slot.$i': 0,
            'enemy_hp.$i': 9999,
            'enemy_hp_max.$i': 9999,
          },
          for (var i = 0; i < 29; i++) 'items.$i': 96 + i,
          for (var i = 0; i < 30; i++) 'equipment.$i': 37 + i,
          for (var i = 0; i < 15; i++) 'key_items.$i': 140 + i,
          for (var i = 0; i < 5; i++) ...{
            'char_weapon.$i': 33,
            'char_armor.$i': 70,
            'char_accessory.$i': 87,
          },
          for (var i = 0; i < 3; i++) ...{
            'party_member.$i': i * 2,
            'party_slot.$i': 0,
            'party_hp.$i': 999,
            'party_hp_max.$i': 999,
          },
        };
        for (final locale in AppLocales.supported) {
          for (final v in [_field(), _battle(), full]) {
            await tester.pumpWidget(
              GetMaterialApp(
                translations: AppTranslations(),
                locale: locale,
                theme: ThemeData(brightness: Brightness.dark),
                home: Scaffold(body: ProfileRegistry.buildWidget(profile, v)),
              ),
            );
            expect(tester.takeException(), isNull, reason: '$locale');
          }
        }
      },
    );
  }
}
