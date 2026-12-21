import 'package:dsnes/bottom/top_crop_controller.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/profiles/common/crop_toggle.dart';
import 'package:dsnes/profiles/super_metroid/sm_game.dart';
import 'package:dsnes/profiles/super_metroid/sm_panel.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Stands in for the top screen's crop switch, so the map page shows it.
class _FakeCrop extends GetxService implements TopCropController {
  @override
  final enabled = true.obs;
  @override
  void toggle() => enabled.value = !enabled.value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('advanced view crops the HUD while playing, not on the pause screen', () {
    final p = GameProfile.fromJson(
        jsonDecode(File('assets/profiles/super_metroid.json').readAsStringSync()) as Map<String, dynamic>);
    final c = p.topCrop!;
    expect((c.y, c.h), (31, 193));
    for (final s in [0x8, 0xA, 0x12, 0x1B]) {
      expect(c.scene!.inLevel({'game_state': s}), isTrue, reason: 'state $s');
    }
    for (final s in [0x4, 0xF, 0x13, 0x2A]) {
      expect(c.scene!.inLevel({'game_state': s}), isFalse, reason: 'state $s');
    }
    expect(p.inLevel({'game_state': 0xF}), isTrue, reason: 'the panel stays on while paused');
    expect(SmState({'hud_item': 2}).hudItem, 2);
  });

  test('HUD item icons come from the game tiles, highlighted with palette 4', () {
    final p = GameProfile.fromJson(
        jsonDecode(File('assets/profiles/super_metroid.json').readAsStringSync()) as Map<String, dynamic>);
    expect(p.tiles.keys, ['missiles', 'supers', 'power_bombs', 'grapple', 'xray']);
    final m = p.tiles['missiles']!;
    expect((m.bg, m.bpp, m.width, m.height), (3, 2, 24, 16));
    expect(m.entries, [0x344B, 0x3449, 0x744B, 0x344C, 0x344A, 0x744C]);
    expect(m.highlighted.first, 0x304B, reason: 'palette 5 swapped for 4, flips kept');
    expect(m.highlighted[2], 0x704B);
    for (final t in p.tiles.values) {
      expect(t.source, contains('pjboy-sm-bank-logs'));
      expect(t.active({'game_state': 8}), isTrue);
      expect(t.active({'game_state': 0xF}), isFalse, reason: 'pause screen loads other tiles');
    }
  });


  test('unknown values stay unknown', () {
    final s = SmState(const {});
    expect(s.area, isNull);
    expect(s.itemCount, isNull);
    expect(s.has(smItems.first), isNull);
    expect(s.defeated(smBosses.first), isNull);
  });

  test('new game: 0%, no tanks', () {
    final s = SmState(const {
      'area': 0,
      'energy': 99,
      'energy_max': 99,
      'reserve_max': 0,
      'missiles_max': 0,
      'supers_max': 0,
      'power_bombs_max': 0,
      'items_collected': 0,
      'beams_collected': 0,
    });
    expect(s.area, 'Crateria');
    expect(s.tanks, 0);
    expect(s.energyDigits, 99);
    expect(s.itemCount, 0);
  });

  test('everything collected is 100%', () {
    final items = smItems.fold<int>(0, (a, i) => a | i.bit);
    final beams = smBeams.fold<int>(0, (a, i) => a | i.bit);
    final s = SmState({
      'energy_max': 1499,
      'reserve_max': 400,
      'missiles_max': 230,
      'supers_max': 50,
      'power_bombs_max': 50,
      'items_collected': items,
      'beams_collected': beams,
    });
    expect(s.tanks, 14);
    expect(s.itemCount, 100);
  });

  test('energy tanks, items, bosses and time', () {
    final s = SmState(const {
      'energy': 250, 'energy_max': 299,
      'items_collected': 0x1004, 'items_equipped': 0x0004, // morph + bombs, bombs off
      'boss_bits.1': 0x1, 'boss_bits.2': 0x2, // Kraid, Crocomire
      'time_hours': 1, 'time_min': 5, 'time_sec': 9,
    });
    expect(s.tanks, 2);
    expect(s.fullTanks, 2);
    expect(s.energyDigits, 50);
    final morph = smItems.firstWhere((i) => i.name == 'Morph Ball');
    final bombs = smItems.firstWhere((i) => i.name == 'Bombs');
    expect(s.has(morph), isTrue);
    expect(s.has(bombs), isTrue);
    expect(s.has(bombs, equipped: true), isFalse);
    expect(s.defeated(smBosses.firstWhere((b) => b.name == 'Kraid')), isTrue);
    expect(s.defeated(smBosses.firstWhere((b) => b.name == 'Ridley')), isFalse);
    expect(s.defeated(smBosses.firstWhere((b) => b.name == 'Crocomire')), isTrue);
    expect(s.time, '1:05:09');
  });

  test('the map holds its last frame during a door transition', () {
    final c = SmPanelController();
    final before = {'game_state': 8, 'room_x': 3, 'samus_x': 0x80};
    expect(c.mapValues(before), before);
    expect(c.mapValues({'game_state': 0xB, 'room_x': 9, 'samus_x': 0x80}), before);
    final after = {'game_state': 8, 'room_x': 9, 'samus_x': 0x10};
    expect(c.mapValues(after), after);
  });

  test('explored map layout: pages, padding row, MSB first', () {
    final m = SmMap(const {
      'map_explored.4': 0x80, // (0, 0)
      'map_explored.9': 0x01, // (15, 1): row 2, byte 1, bit 0
      'map_explored.132': 0x40, // (33, 0): right page
      'room_x': 3, 'room_y': 2, 'samus_x': 0x180, 'samus_y': 0x40,
    });
    expect(m.explored(0, 0), isTrue);
    expect(m.explored(1, 0), isFalse);
    expect(m.explored(0, 5), isNull);
    expect(m.explored(15, 1), isTrue);
    expect(m.explored(33, 0), isTrue);
    expect(m.explored(32, 0), isFalse);
    expect(m.samus, (4, 2));
  });

  group('panel pages fit the bottom screen without scrolling', () {
    final items = smItems.fold<int>(0, (a, i) => a | i.bit);
    final full = <String, int?>{
      'game_state': 8,
      'area': 3,
      'energy': 1234,
      'energy_max': 1499,
      'reserve': 300,
      'reserve_max': 400,
      'missiles': 200,
      'missiles_max': 230,
      'supers': 50,
      'supers_max': 50,
      'power_bombs': 45,
      'power_bombs_max': 50,
      'items_collected': items,
      'items_equipped': items & ~0x2000,
      'beams_collected': 0x100F,
      'beams_equipped': 0x100B,
      'time_hours': 12,
      'time_min': 34,
      'time_sec': 56,
      'reserve_mode': 1,
      for (var a = 0; a < 8; a++) 'boss_bits.$a': 0x7,
      for (var i = 0; i < 256; i++) 'map_explored.$i': i.isEven ? 0xF0 : 0x0F,
      'room_x': 10,
      'room_y': 5,
      'samus_x': 0x100,
      'samus_y': 0x80,
    };
    for (final locale in AppLocales.supported) {
      for (final (size, ratio) in [(const Size(1240, 1080), 2.30625), (const Size(1080, 1240), 1.5)]) {
        for (final values in [const <String, int?>{}, full]) {
          testWidgets('${AppLocales.tagOf(locale)} ${size.width.toInt()} ${values.isEmpty ? 'unknown' : 'full'}', (
            tester,
          ) async {
            // The Thor's bottom screen as the panel sees it: 1240x1080 px at
            // density 2.30625 (538x468 dp), and the emulator's 1080x1240 at 1.5.
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = ratio;
            addTearDown(tester.view.reset);
            addTearDown(Get.reset);
            Get.put<TopCropController>(_FakeCrop());
            final profile = GameProfile.fromJson(const {'id': 'super_metroid', 'title': 'Super Metroid'});
            await tester.pumpWidget(
              GetMaterialApp(
                translations: AppTranslations(),
                locale: locale,
                fallbackLocale: AppLocales.fallback,
                theme: ThemeData(brightness: Brightness.dark),
                // Room for the status strip and the RetroAchievements tabs.
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.only(top: 34),
                    child: SmPanel(profile: profile, values: values),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            // The map has most of the page, whatever the HUD shows.
            final map = find.ancestor(
              of: find.byIcon(Icons.open_in_full_rounded),
              matching: find.byType(Container),
            );
            final page = tester.getSize(find.byType(SmPanel)).height;
            expect(tester.getSize(map.first).height, greaterThan(page * 0.55));
            expect(find.byType(CropToggle), values.isEmpty ? findsNothing : findsOneWidget);
            await tester.tap(find.byIcon(Icons.chevron_right_rounded));
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(find.textContaining('Morph Ball'), findsOneWidget);
            await tester.tap(find.byIcon(Icons.chevron_right_rounded));
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(find.textContaining('Kraid'), findsOneWidget);
            // Back to the map: a tap opens it in full, X closes it.
            await tester.tap(find.byIcon(Icons.chevron_right_rounded));
            await tester.pump();
            await tester.tap(find.byIcon(Icons.open_in_full_rounded));
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(find.byType(InteractiveViewer), findsOneWidget);
            await tester.tap(find.byIcon(Icons.close_rounded));
            await tester.pump();
            expect(find.byType(InteractiveViewer), findsNothing);
            expect(find.byIcon(Icons.open_in_full_rounded), findsOneWidget);
          });
        }
      }
    }
  });
}
