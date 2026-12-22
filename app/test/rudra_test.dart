import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/profiles/rudra/rudra_map.dart';
import 'package:dsnes/profiles/rudra/rudra_music.dart';
import 'package:dsnes/profiles/rudra/rudra_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  test('party: only marked slots, none before a game is loaded', () {
    expect(RudraPanel.party(const {}), isEmpty);
    expect(RudraPanel.party(const {'slot_flags.0': 128, 'slot_flags.1': 0, 'slot_flags.2': 128}), [0, 2]);
  });

  for (final locale in AppLocales.supported) {
    testWidgets('full party and mantra guide fit, $locale', (tester) async {
      tester.view.physicalSize = const Size(1080, 1240);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
      final json = jsonDecode(File('assets/profiles/rudra.json').readAsStringSync()) as Map<String, dynamic>;
      final values = <String, int?>{
        'money': 999999,
        for (var i = 0; i < 4; i++) ...{
          'slot_flags.$i': 128, 'level.$i': 99, 'to_next.$i': 65535, 'hp.$i': 999, 'hp_max.$i': 999,
          'mp.$i': 255, 'mp_max.$i': 255, 'strength.$i': 99, 'agility.$i': 99, 'speed.$i': 99, 'spirit.$i': 99,
        },
      };
      await tester.pumpWidget(GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: AppLocales.fallback,
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(body: RudraPanel(profile: GameProfile.fromJson(json), values: values)),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('999999 Ragu'), findsOneWidget);
      expect(find.text('999 / 999'), findsWidgets);
      await tester.tap(find.byType(Tab).at(2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('SERE'), findsOneWidget);
    });
  }

  test('map: only whole answers are maps, and only what was seen counts', () {
    Uint8List bytes(int w, int h, Set<(int, int)> seen) {
      final b = Uint8List(16 + w * h * 256);
      final d = ByteData.sublistView(b);
      for (final (i, v) in [w, h, 2, 1].indexed) {
        d.setInt32(i * 4, v, Endian.little);
      }
      for (final (x, y) in seen) {
        b[16 + (y * 8 * w * 8 + x * 8) * 4 + 3] = 255;
      }
      return b;
    }

    expect(RudraMapData.parse(null), isNull);
    expect(RudraMapData.parse(Uint8List(16)), isNull);
    expect(RudraMapData.parse(Uint8List.sublistView(bytes(9, 7, {}), 0, 99)), isNull);
    final map = RudraMapData.parse(bytes(9, 7, {(3, 1), (4, 3)}))!;
    expect((map.width, map.height, map.column, map.row), (9, 7, 2, 1));
    expect(map.seen, const Rect.fromLTRB(1, 0, 6, 5));
    // The plan has ink around a lone block, and nothing where not seen.
    final plan = map.plan();
    int alpha(int x, int y) => plan[(y * 72 + x) * 4 + 3];
    expect((alpha(24, 8), alpha(31, 15), alpha(23, 8), alpha(32, 8)), (255, 255, 0, 0));
    expect(plan[(8 * 72 + 24) * 4], (RudraMapData.ink.r * 255).round());
    expect(plan[(11 * 72 + 27) * 4], isNot((RudraMapData.ink.r * 255).round()));
  });

  testWidgets('soundtrack: plays, steps and stops through the emulator', (tester) async {
    const channel = MethodChannel('test/emu');
    var song = -1;
    final asked = <int>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stage') return [song, -1, 0];
      song = (call.arguments as Map)['song'] as int;
      asked.add(song);
      return true;
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: const Scaffold(body: RudraMusic(channel: channel)),
    ));
    await tester.tap(find.text('Tema 2'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    expect(asked, [2, 3, 2, -1]);
    expect(rudraSongs, isNot(contains(0x2E)));
    await tester.pumpWidget(const SizedBox());
  });
}
