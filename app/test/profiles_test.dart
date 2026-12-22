import 'package:dsnes/core/memory/retroarch_protocol.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/dkc2/dkc2_levels.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:dsnes/ui/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

CoreStatus playing(String name) =>
    CoreStatus(state: CoreState.playing, system: 'super_nes', gameName: name);

/// Addresses with no public source, filled in from a measurement on the
/// AYN Thor with the maintainer's approval (see each watch's source).
const _measuredOnly = {
  'rudra.slot_flags',
  'rudra.level', 'rudra.attack', 'rudra.defence', 'rudra.magic_defence',
  'smrpg.battle_fp', 'smrpg.party_status', 'aladdin.in_level', 'aladdin.red_gems', 'mmpr_movie.in_game'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProfileRegistry registry;

  setUpAll(() async => registry = await ProfileRegistry.load());

  test('every profile has a widget and no invented addresses', () {
    expect(registry.profiles.map((p) => p.id), containsAll(['dkc1', 'dkc2', 'dkc3', 'issd', 'super_metroid']));
    for (final p in registry.profiles) {
      expect(ProfileRegistry.buildWidget(p, const {}), isNotNull, reason: p.id);
      for (final w in p.watches) {
        expect(w.source, isNotNull, reason: '${p.id}.${w.id} needs a source');
        // An address is only filled in with a source that can be checked.
        if (w.isConfirmed && !_measuredOnly.contains('${p.id}.${w.id}')) {
          expect(w.source, contains('https://'),
              reason: '${p.id}.${w.id}: a filled-in address needs a source URL');
        }
      }
      for (final e in p.constants.entries) {
        expect(e.value, isNull, reason: '${p.id}.${e.key}: constants stay TODO until confirmed');
      }
    }
  });

  group('DKC2 progress', () {
    test('flag bits follow the Archipelago formula', () {
      // Level 0x03 (Pirate Panic): word 0, bit 3. Level 0x6C: word 6, bit 12.
      final v = {'stage_flags.0': 1 << 3, 'stage_flags.6': 1 << 12};
      expect(dkc2Flag(v, 'stage_flags', 0x03), isTrue);
      expect(dkc2Flag(v, 'stage_flags', 0x04), isFalse);
      expect(dkc2Flag(v, 'stage_flags', 0x6C), isTrue);
      expect(dkc2Flag(v, 'stage_flags', 0x99), isNull); // word 9 unknown
    });

    test('level table: unique ids, bonus counts', () {
      final ids = [for (final w in dkc2Worlds) for (final l in w.levels) l.id];
      expect(ids.toSet().length, ids.length);
      expect(dkc2LevelById(0x0C)?.$2.bonusRooms.length, 3); // Mainbrace Mayhem
      expect(dkc2LevelById(0x09)?.$2.boss, isTrue); // Krow's Nest
    });

    testWidgets('level and map views render in all languages', (tester) async {
      tester.view.physicalSize = const Size(1080, 1240);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
      final profile = registry.profiles.firstWhere((x) => x.id == 'dkc2');
      for (final locale in AppLocales.supported) {
        for (final nmi in [0x8CE9, 0x1234]) {
          final values = {
            ...profile.emptyValues,
            'nmi_pointer': nmi,
            'level_id': 0x0C,
            'kong_letters': 0x05,
            'stage_flags.0': 0xFFFF,
            'dk_coin_flags.0': 1 << 0x0C,
            'bonus_flags.7': 1 << 0x08,
            'lives': 12,
            'kremkoins': 3,
          };
          await tester.pumpWidget(GetMaterialApp(
            translations: AppTranslations(),
            locale: locale,
            theme: Snes.theme(),
            home: Scaffold(body: ProfileRegistry.buildWidget(profile, values)),
          ));
          expect(tester.takeException(), isNull, reason: '$locale nmi=$nmi');
          expect(find.text('Mainbrace Mayhem'), findsOneWidget);
        }
      }
    });
  });

  test('HUD hiding: SMK on mode 0 lines, Super Castlevania IV on a mode 1 strip', () {
    final smk = registry.profiles.firstWhere((p) => p.id == 'smk').topCrop!;
    expect((smk.hideBg, smk.hideBgModes, smk.cleanLines), (2, 1, 0));
    final cv4 = registry.profiles.firstWhere((p) => p.id == 'castlevania4');
    final c = cv4.topCrop!;
    expect((c.y, c.h, c.hideBg, c.hideBgModes, c.cleanLines), (0, 224, 3, 2, 32));
    // In a block only while the timer runs (not on the name entry screen).
    expect(cv4.inLevel({'game_state': 4, 'time': 439}), isTrue);
    expect(cv4.inLevel({'game_state': 4, 'time': 0}), isFalse);
    expect(cv4.inLevel({'game_state': 1, 'time': 439}), isFalse);
  });

  test('Battletoads & Double Dragon: panel only in a level, HUD strip hidden', () {
    final p = registry.profiles.firstWhere((p) => p.id == 'btdd');
    expect(p.inLevel({'screen': 0, 'in_game': 1, 'p1_lives': 3}), isTrue);
    expect(p.inLevel({'screen': 0x15, 'in_game': 1, 'p1_lives': 3}), isFalse);
    expect(p.inLevel({'screen': 0, 'in_game': 0, 'p1_lives': 3}), isFalse);
    expect(p.inLevel({'screen': 0, 'in_game': 1, 'p1_lives': 0xFF}), isFalse);
    final c = p.topCrop!;
    expect((c.y, c.h, c.hideBg, c.hideBgModes, c.cleanLines), (0, 224, 3, 2, 20));
  });

  test('Aladdin: panel only in a level, HUD hidden on the top screen', () {
    final p = registry.profiles.firstWhere((p) => p.id == 'aladdin');
    expect(p.inLevel({'in_level': 1}), isTrue);
    expect(p.inLevel({'in_level': 0}), isFalse);
    // $08DB changes when Aladdin is hit: not part of the rule.
    expect(p.inLevel({'in_level': 1, 'hp': 2}), isTrue);
    // A lost life drops the flag for about a second: the panel stays.
    expect(p.scene!.holdMs, 3000);
    final c = p.topCrop!;
    expect((c.y, c.h, c.hideBg, c.hideBgModes, c.cleanLines), (0, 224, 3, 2, 40));
  });

  test('Power Rangers: The Movie: panel only while a stage is played', () {
    final p = registry.profiles.firstWhere((p) => p.id == 'mmpr_movie');
    expect(p.inLevel({'in_game': 1}), isTrue);
    // Title and character select screens.
    expect(p.inLevel({'in_game': 0}), isFalse);
  });

  test('SceneHold keeps a level for holdMs after the rule stops holding', () {
    final t0 = DateTime(2026);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
    final hold = SceneHold(3000);
    expect(hold.apply(null, at(0)), isNull);
    expect(hold.apply(false, at(0)), isFalse);
    expect(hold.apply(true, at(100)), isTrue);
    expect(hold.apply(false, at(1300)), isTrue);
    expect(hold.apply(null, at(3000)), isTrue);
    expect(hold.apply(false, at(3100)), isFalse);
    expect(hold.apply(true, at(3200)), isTrue);
    expect(SceneHold(0).apply(false, at(0)), isFalse);
    final none = SceneHold(0)..apply(true, at(0));
    expect(none.apply(false, at(1)), isFalse);
  });

  test('ISS Deluxe: HUD hidden on the top screen in live play only', () {
    final p = registry.profiles.firstWhere((p) => p.id == 'issd');
    final c = p.topCrop!;
    expect((c.y, c.h, c.hideBg, c.hideBgModes, c.cleanLines), (0, 224, 3, 2, 0));
    // Radar dots and flags: name table 1 sprite tiles.
    expect(c.objTiles, containsAll([0x184, 0x186, 0x194, 0x195, 0x196, 0x18A, 0x18B, 0x18D, 0x18E]));
    // The tint behind the radar and names: color math off on mode 1 lines.
    expect(c.mathOffModes, 2);
    expect(c.cleans, isTrue);
    expect(c.scene!.inLevel({'game_mode1': 6, 'game_mode2': 8}), isTrue);
    expect(c.scene!.inLevel({'game_mode1': 6, 'game_mode2': 0x0A}), isFalse);
    expect(c.scene!.inLevel({'game_mode1': 6, 'game_mode2': 0x13}), isFalse);
  });

  test('Color math off: SMK on mode 7 lines, others not at all', () {
    final smk = registry.profiles.firstWhere((p) => p.id == 'smk').topCrop!;
    expect(smk.mathOffModes, 0x80);
    final cv4 = registry.profiles.firstWhere((p) => p.id == 'castlevania4').topCrop!;
    expect(cv4.mathOffModes, 0);
    expect(cv4.objTiles, isEmpty);
  });

  test('every game has a description for Settings → Supported games', () {
    final keys = AppTranslations().keys;
    for (final p in registry.profiles) {
      for (final lang in keys.keys) {
        expect(keys[lang]!['game_desc_${p.id}'], isNotNull, reason: '${p.id} in $lang');
      }
    }
  });

  test('DKC1 has no DK Coin', () {
    final dkc1 = registry.profiles.firstWhere((p) => p.id == 'dkc1');
    expect(dkc1.watches.map((w) => w.id), isNot(contains('dk_coin')));
  });

  test('ISS Deluxe reads 22 player positions as arrays', () {
    final p = registry.profiles.firstWhere((x) => x.id == 'issd');
    final px = p.watches.firstWhere((w) => w.id == 'player_x');
    expect(px.count, 22);
    expect(px.keys.first, 'player_x.0');
    expect(px.keys.last, 'player_x.21');
    expect(p.emptyValues.keys, containsAll(['player_y.21', 'ball_x', 'home_score']));
    expect(p.emptyValues.keys, containsAll(['pitch_length', 'pitch_width', 'player_active.21']));
  });

  test('ISS Deluxe is in a match only in game mode 6 with live play', () {
    final p = registry.profiles.firstWhere((x) => x.id == 'issd');
    expect(p.inLevel({'game_mode1': 6, 'game_mode2': 0x08}), isTrue);
    expect(p.inLevel({'game_mode1': 6, 'game_mode2': 0x13}), isTrue); // replay
    expect(p.inLevel({'game_mode1': 6, 'game_mode2': 0x0C}), isFalse); // main menu
    expect(p.inLevel({'game_mode1': 3, 'game_mode2': 0x08}), isFalse); // attract demo
    expect(p.inLevel({'game_mode1': null, 'game_mode2': 0x08}), isNull);
  });

  group('detection by file name', () {
    final cases = {
      'Donkey Kong Country (USA)': 'dkc1',
      'Donkey Kong Country (USA) (Rev 2)': 'dkc1',
      'Donkey Kong Country (Europe) (En,Fr,De)': 'dkc1',
      'Super Donkey Kong (Japan)': 'dkc1',
      "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)": 'dkc2',
      'Super Donkey Kong 2 - Dixie & Diddy (Japan)': 'dkc2',
      "Donkey Kong Country 3 - Dixie Kong's Double Trouble! (USA) (En,Fr)": 'dkc3',
      'Super Donkey Kong 3 - Nazo no Krems Shima (Japan)': 'dkc3',
      'International Superstar Soccer Deluxe (USA)': 'issd',
      'International Superstar Soccer Deluxe (Europe)': 'issd',
      'Jikkyou World Soccer 2 - Fighting Eleven (Japan)': 'issd',
      'International Superstar Soccer (USA)': null,
      'Super Metroid (Japan, USA) (En,Ja)': 'super_metroid',
      'Super Metroid (Europe) (En,Fr,De)': 'super_metroid',
      'Super Mario Kart (USA)': 'smk',
      'Super Mario RPG - Legend of the Seven Stars (USA)': 'smrpg',
      'Super Castlevania IV (USA)': 'castlevania4',
      'Akumajou Dracula (Japan)': 'castlevania4',
      'Battletoads-Double Dragon (USA)': 'btdd',
      'Battletoads-Double Dragon (Europe)': 'btdd',
      'Battletoads & Double Dragon - The Ultimate Team (E)': 'btdd',
      'Battletoads in Battlemaniacs (USA)': null,
      'Super Castlevania IV (Europe)': null,
      'Castlevania - Dracula X (USA)': null,
      'Aladdin (USA)': 'aladdin',
      'Aladdin (Europe)': 'aladdin',
      'Mighty Morphin Power Rangers - The Movie (USA)': 'mmpr_movie',
      'Mighty Morphin Power Rangers - The Movie (Europe)': 'mmpr_movie',
      'Mighty Morphin Power Rangers_ The Movie': 'mmpr_movie',
      'Mighty Morphin Power Rangers (USA)': null,
      'Mighty Morphin Power Rangers - The Fighting Edition (USA)': null,
    };
    cases.forEach((name, id) {
      test(name, () => expect(registry.match(playing(name))?.id, id));
    });
    test('Super Metroid by CRC (NTSC and PAL), whatever the file name', () {
      for (final crc in [0xD63ED5F8, 0xAD2CBF9C]) {
        final s = CoreStatus(state: CoreState.playing, system: 'super_nes', gameName: 'sm', crc32: crc);
        expect(registry.match(s)?.id, 'super_metroid');
      }
    });
  });

  group('panels render without overflow (bottom screen, all languages)', () {
    for (final p in ['dkc1', 'dkc2', 'dkc3', 'issd', 'super_metroid', 'smk', 'smrpg', 'castlevania4', 'btdd', 'aladdin', 'mmpr_movie', 'rudra']) {
      for (final locale in AppLocales.supported) {
        testWidgets('$p ${AppLocales.tagOf(locale)}', (tester) async {
          // 1080x1240 px at 1.5x (the emulator's overlay display density).
          tester.view.physicalSize = const Size(1080, 1240);
          tester.view.devicePixelRatio = 1.5;
          addTearDown(tester.view.reset);
          final profile = registry.profiles.firstWhere((x) => x.id == p);
          // Rudra shows a note until a slot of the party is taken: one is, the rest is unknown.
          final values = p == 'rudra' ? const {'slot_flags.0': 128} : const <String, int?>{};
          await tester.pumpWidget(GetMaterialApp(
            translations: AppTranslations(),
            locale: locale,
            fallbackLocale: AppLocales.fallback,
            theme: ThemeData(brightness: Brightness.dark),
            home: Scaffold(body: ProfileRegistry.buildWidget(profile, values)),
          ));
          expect(tester.takeException(), isNull);
          expect(find.textContaining('?'), findsWidgets);
        });
      }
    }
  });
}
