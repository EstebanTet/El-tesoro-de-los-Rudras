import 'package:dsnes/profiles/aladdin/aladdin_gems.dart';
import 'package:dsnes/profiles/aladdin/aladdin_panel.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Values read on an AYN Thor (USA ROM): see assets/profiles/aladdin.json.
void main() {
  test('level: the chapter counter starts at 0', () {
    expect(aladdinLevel(0), '1');
    expect(aladdinLevel(2), '3');
    expect(aladdinLevel(null), '?');
  });

  test('lives: the HUD shows one less than the counter', () {
    expect(aladdinLives(3), '2');
    expect(aladdinLives(0), '0');
    expect(aladdinLives(null), '?');
  });

  test('stage: from 0, hidden when the level has only one', () {
    expect(aladdinStage(0, 0), '1');
    expect(aladdinStage(4, 2), '3');
    expect(aladdinStage(6, 0), isNull);
    expect(aladdinStage(0, null), isNull);
  });

  test('red gems: ten per level, each with its own bit, 70 in the game', () {
    for (final stages in aladdinRedGems) {
      final bits = stages.expand((s) => s).toList();
      expect(bits.length, 10);
      expect(bits.fold(0, (a, b) => a | b), 0x3E1F);
    }
    expect(aladdinRedGems.expand((c) => c).expand((s) => s).length, 70);
  });

  test('red gems of the stage, from the mask', () {
    // Stage 5-2 after its first red gem: 0800h (measured).
    expect(aladdinStageGems(4, 1, 0x0800), [true, false, false, false]);
    // Gems of other stages of the level only count for the level.
    expect(aladdinStageGems(4, 2, 0x0800), [false]);
    expect(aladdinChapterGems(4, 0x0800), (1, 10));
    expect(aladdinChapterGems(0, 0x3E1F), (10, 10));
    expect(aladdinStageGems(0, 3, 0), isEmpty);
    expect(aladdinStageGems(0, 0, null), isNull);
    expect(aladdinStageGems(7, 0, 0), isNull);
    expect(aladdinChapterGems(null, 0), isNull);
  });

  testWidgets('the panel fits above the view button on the AYN Thor', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final registry = await tester.runAsync(ProfileRegistry.load);
    final profile = registry!.profiles.firstWhere((p) => p.id == 'aladdin');
    // 1240x1080 at 2.31x, less the status bar (33) and the button (58).
    tester.view.physicalSize = const Size(537, 377);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final locale in AppLocales.supported) {
      for (final (chapter, stage, hp) in [(0, 2, 3), (2, 0, 10), (0, 3, 5), (6, 0, 10)]) {
        await tester.pumpWidget(GetMaterialApp(
          key: UniqueKey(),
          translations: AppTranslations(),
          locale: locale,
          home: Scaffold(
            body: ProfileRegistry.buildWidget(profile, {
              'in_level': 1, 'chapter': chapter, 'stage': stage, 'red_gems': 0x0A1D, //
              'lives': 9, 'hp': 2, 'hp_max': hp, 'apples': 99, 'gems': 99,
            }),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
