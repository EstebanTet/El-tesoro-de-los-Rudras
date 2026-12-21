import 'package:dsnes/controls/touch_layout_page.dart';
import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  group('TouchLayoutGeometry (same rules as PortraitLayout.kt)', () {
    // 1080x2400 px at 2.5: 432x960 dp, a 44 dp cutout.
    final g = TouchLayoutGeometry(432, 960, 44);

    test('defaults: pad above a 7% margin, game centered above it', () {
      expect(g.padHeight, closeTo(259.2, 0.01)); // 3/5 of the width
      expect(g.defaultPadTop, closeTo(960 - 67.2 - 259.2, 0.01));
      expect(g.gameHeight, 324);
      expect(g.defaultGameTop, closeTo(44 + (g.defaultPadTop - 44 - 324) / 2, 0.01));
      expect(g.gameTop(null), g.defaultGameTop);
      expect(g.padTop(null), g.defaultPadTop);
    });

    test('custom tops stay on screen and off the camera', () {
      expect(g.gameTop(0), 44);
      expect(g.gameTop(1), 960 - 324);
      expect(g.padTop(1), 960 - g.padHeight);
      expect(g.padTop(0.25), 240);
    });
  });

  group('TouchLayoutPage', () {
    late AppConfig config;
    late AppConfig? saved;

    Future<TouchLayoutController> pump(WidgetTester tester, Locale locale) async {
      Get.reset();
      saved = null;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final c = Get.put(TouchLayoutController(
        read: () => config,
        write: (next) async => saved = config = next,
      ));
      await tester.pumpWidget(GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: const Locale('en', 'US'),
        initialRoute: '/layout',
        getPages: [
          GetPage(name: '/', page: () => const Scaffold()),
          GetPage(name: '/layout', page: () => const TouchLayoutPage()),
        ],
      ));
      await tester.pumpAndSettle();
      return c;
    }

    for (final locale in const [Locale('en', 'US'), Locale('es', 'ES'), Locale('fr', 'FR'), Locale('pt', 'BR')]) {
      testWidgets('renders in $locale', (tester) async {
        config = const AppConfig();
        await pump(tester, locale);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('touch-layout-pad')), findsOneWidget);
      });
    }

    testWidgets('drag the pad and the game, save, restore', (tester) async {
      config = const AppConfig();
      final c = await pump(tester, const Locale('en', 'US'));
      final g = TouchLayoutGeometry(432, 960, 0);

      // Drag the pad up by 200 dp.
      final padCenter = tester.getCenter(find.byKey(const ValueKey('touch-layout-pad')));
      await tester.dragFrom(padCenter, const Offset(0, -200));
      await tester.pump();
      expect(c.padTop.value! * 960, closeTo(g.defaultPadTop - 200, 1));
      expect(c.gameTop.value, isNull);

      // Drag the game (above the pad's new place) down by 60 dp.
      await tester.dragFrom(Offset(216, g.defaultGameTop + 20), const Offset(0, 60));
      await tester.pump();
      expect(c.gameTop.value, isNotNull);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved!.portraitPadTop, c.padTop.value);
      expect(saved!.portraitGameTop, c.gameTop.value);

    });

    testWidgets('restore shows the defaults; saving then stores no position', (tester) async {
      config = const AppConfig().copyWith(portraitGameTop: 0.3, portraitPadTop: 0.5);
      final c2 = await pump(tester, const Locale('en', 'US'));
      expect(c2.padTop.value, 0.5);
      expect(tester.getTopLeft(find.byKey(const ValueKey('touch-layout-pad'))).dy, 480);
      await tester.tap(find.text('Restore'));
      await tester.pump();
      expect(c2.padTop.value, isNull);
      expect(c2.gameTop.value, isNull);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved!.portraitPadTop, isNull);
      expect(saved!.portraitGameTop, isNull);
    });
  });

  test('AppConfig keeps the layout and drops bad values', () {
    final c = const AppConfig().copyWith(portraitGameTop: 0.2, portraitPadTop: 0.6);
    final back = AppConfig.fromJson(c.toJson());
    expect((back.portraitGameTop, back.portraitPadTop), (0.2, 0.6));
    expect(back.withDefaultPortraitLayout().portraitPadTop, isNull);
    expect(AppConfig.fromJson({'portraitGameTop': 3, 'portraitPadTop': -1}).portraitGameTop, isNull);
    expect(const AppConfig().touchDiagonals, isTrue);
  });
}
