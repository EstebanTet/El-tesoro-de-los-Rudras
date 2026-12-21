import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/profiles/smk/smk_game.dart';
import 'package:dsnes/profiles/smk/smk_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

Map<String, int?> race() => {
  'game_type': 0,
  'course': 3,
  'coins': 7,
  'item_box': 0,
  'item': 5,
  'time_min': 1,
  'time_sec': 5,
  'time_cs': 9,
  'checkpoints': 4,
  'cp_x.0': 100,
  'cp_y.0': 100,
  'cp_x.1': 900,
  'cp_y.1': 100,
  'cp_x.2': 900,
  'cp_y.2': 900,
  'cp_x.3': 100,
  'cp_y.3': 900,
  for (var i = 0; i < 8; i++) ...{
    'racer_char.$i': i * 2,
    'racer_x.$i': 100 + i * 100,
    'racer_y.$i': 120,
    'racer_rank.$i': (7 - i) * 2,
    'racer_lap.$i': 129,
  },
  'racer_lap.7': 133,
};

void main() {
  test('unknown values stay unknown', () {
    final s = SmkState(const {});
    expect(s.racerCount, 8);
    expect(s.player.rank, isNull);
    expect(s.player.character, isNull);
    expect(s.time, isNull);
    expect(s.courseLine, isEmpty);
  });

  test('race decoding: rank, lap, item, time, course line', () {
    final s = SmkState(race());
    expect(s.player.character?.name, smkCharacters[0]!.name);
    expect(s.player.rank, 8);
    expect(s.player.lap, 2);
    expect(s.racers[7].finished, isTrue);
    expect(s.racers[7].rank, 1);
    expect(s.standings.first.index, 7);
    expect(s.item, 'Red Shell');
    expect(s.time, '1\'05"09');
    expect(s.courseLine, [(100, 100), (900, 100), (900, 900), (100, 900)]);
  });

  test('empty box, Mushroom and unknown item', () {
    expect(SmkState(const {'item': 0, 'item_box': 60}).item, '');
    expect(SmkState(const {'item': 0, 'item_box': 52}).item, 'Mushroom');
    expect(SmkState(const {'item': 4}).item, isNull);
  });

  test('time trial races two karts', () {
    expect(SmkState(const {'game_type': 4}).racerCount, 2);
  });

  group('panel pages fit the bottom screen', () {
    for (final locale in AppLocales.supported) {
      for (final (size, ratio) in [(const Size(1240, 1080), 2.30625), (const Size(1080, 1240), 1.5)]) {
        for (final values in [const <String, int?>{}, race()]) {
          testWidgets('${AppLocales.tagOf(locale)} ${size.width.toInt()} ${values.isEmpty ? 'unknown' : 'race'}', (
            tester,
          ) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = ratio;
            addTearDown(tester.view.reset);
            addTearDown(Get.reset);
            final profile = GameProfile.fromJson(const {'id': 'smk', 'title': 'SMK'});
            await tester.pumpWidget(
              GetMaterialApp(
                translations: AppTranslations(),
                locale: locale,
                fallbackLocale: AppLocales.fallback,
                theme: ThemeData(brightness: Brightness.dark),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.only(top: 34),
                    child: SmkPanel(profile: profile, values: values),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            await tester.tap(find.byIcon(Icons.chevron_right_rounded));
            await tester.pump();
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
