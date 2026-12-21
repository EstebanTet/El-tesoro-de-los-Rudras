import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/mmpr_movie/mmpr_panel.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Rules of the Power Rangers: The Movie panel, as measured on an AYN Thor
/// (see assets/profiles/mmpr_movie.json).
void main() {
  test('player 2 joins, can join or is not available', () {
    expect(mmprPlayerTwoIn(0x01), isTrue);
    expect(mmprPlayerTwoIn(0x05), isTrue);
    expect(mmprPlayerTwoIn(0x02), isFalse);
    expect(mmprPlayerTwoAvailable(0x02), isTrue);
    expect(mmprPlayerTwoAvailable(0x07), isFalse);
  });

  test('stage and area from the area byte, with the stage boss', () {
    expect(mmprStage(0x01)?.label, '1-1');
    expect(mmprStage(0x04)?.label, '1-4');
    expect(mmprStage(0x04)?.boss, 'Mirror Maniac');
    expect(mmprStage(0x05)?.label, '2-1');
    expect(mmprStage(0x07)?.boss, 'Cannon Top');
    expect(mmprStage(0x0A)?.label, '3-3');
    expect(mmprStage(0x0D)?.boss, 'Magnet Brain');
    expect(mmprStage(0x11)?.label, '5-4');
    expect(mmprStage(0x15)?.boss, 'Main Frame');
    expect(mmprStage(0x16)?.label, '7');
    expect(mmprStage(0x16)?.boss, 'Ivan Ooze');
    expect(mmprStage(0), isNull);
    expect(mmprStage(0x17), isNull);
  });

  test('rangers before and after morphing', () {
    expect(mmprRanger(0x05)?.name, 'Tommy');
    expect(mmprRanger(0x05)?.morphed, isFalse);
    expect(mmprRanger(0x0B)?.name, 'White Ranger');
    expect(mmprRanger(0x0B)?.morphed, isTrue);
    expect(mmprRanger(0x06)?.name, 'Red Ranger');
    expect(mmprRanger(0x0C), isNull);
  });

  test('health boxes and POWER bar', () {
    expect(
      [
        for (final hp in [0, 1, 2, 4, 5, 9]) mmprBoxes(hp),
      ],
      [0, 1, 2, 4, 5, 5],
    );
    expect(
      [
        for (final v in [0, 4, 9, 0x0C, 0x12, 0x18, 0x24]) mmprPowerFilled(v),
      ],
      [0, 1, 2, 3, 4, 6, 6],
    );
    expect(mmprPowerReady(0x17), isFalse);
    expect(mmprPowerReady(0x18), isTrue);
  });

  test('player 2 only when joined', () {
    expect(mmprPlayerTwoIn(0x01), isTrue);
    expect(mmprPlayerTwoIn(0x05), isTrue);
    expect(mmprPlayerTwoIn(0x02), isFalse);
    expect(mmprPlayerTwoIn(0x07), isFalse);
    expect(mmprPlayerTwoIn(null), isFalse);
  });

  test('boss bar scales to the highest health of the fight', () {
    final peak = MmprBossPeak();
    expect(peak.update(74), 1);
    expect(peak.update(66), closeTo(66 / 74, 1e-9));
    // A new phase with more health becomes the new 100 %.
    expect(peak.update(120), 1);
    // The bar goes away: the next fight starts again.
    expect(peak.update(null), 0);
    expect(peak.update(40), 1);
  });

  test('escape timer only in the final area', () {
    expect(mmprEscapeSeconds(0x16, 59), 59);
    expect(mmprEscapeSeconds(0x16, 0), isNull);
    expect(mmprEscapeSeconds(0x04, 59), isNull);
  });

  test('score as the HUD shows it', () {
    expect(mmprScore(1200), '1200');
    expect(mmprScore(10500), '10500');
    expect(mmprScore(null), '?');
  });

  group('fits the Thor bottom screen in landscape', () {
    late ProfileRegistry registry;
    setUpAll(() async => registry = await ProfileRegistry.load());
    const full = {
      'in_game': 1,
      'area': 0x04,
      'difficulty': 2,
      'continues': 4,
      'score': 999999,
      'boss_bar': 2,
      'boss_hp': 0x4A,
      'p2_status': 0x01,
      'p1_character': 0x0A,
      'p1_health': 5,
      'p1_power': 0x18,
      'p1_lives': 9,
      'p2_character': 0x0A,
      'p2_health': 3,
      'p2_power': 0x18,
      'p2_lives': 2,
    };
    for (final (name, p2) in [('two players', 0x01), ('press start', 0x02), ('not available', 0x07)]) {
      for (final locale in AppLocales.supported) {
        testWidgets('$name ${AppLocales.tagOf(locale)}', (tester) async {
          // The Thor's bottom screen turned with the device: 1240x1080 px at
          // 2.30625x, less about 250 px for the status bar and the tabs.
          tester.view.physicalSize = const Size(1240, 820);
          tester.view.devicePixelRatio = 2.30625;
          addTearDown(tester.view.reset);
          final profile = registry.profiles.firstWhere((x) => x.id == 'mmpr_movie');
          await tester.pumpWidget(
            GetMaterialApp(
              translations: AppTranslations(),
              locale: locale,
              fallbackLocale: AppLocales.fallback,
              theme: ThemeData(brightness: Brightness.dark),
              home: Scaffold(body: ProfileRegistry.buildWidget(profile, {...full, 'p2_status': p2})),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Mirror Maniac'), findsOneWidget);
          expect(find.text('PRESS START!'), p2 == 0x02 ? findsOneWidget : findsNothing);
          expect(find.text('Yellow Ranger'), findsNWidgets(p2 == 0x01 ? 2 : 1));
        });
      }
    }
  });
}
