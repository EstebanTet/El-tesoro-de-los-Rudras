import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/ui/single_screen_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

DisplayInfo _display(int id, {required bool isDefault}) => DisplayInfo.fromMap({
  'id': id,
  'name': 'd$id',
  'width': 1920,
  'height': 1080,
  'refreshRate': 60.0,
  'isDefault': isDefault,
});

void main() {
  test('notice only on one screen, once', () {
    final one = [_display(0, isDefault: true)];
    final two = [_display(0, isDefault: true), _display(2, isDefault: false)];
    expect(shouldShowSingleScreenNotice(one, false), isTrue);
    expect(shouldShowSingleScreenNotice(one, true), isFalse);
    expect(shouldShowSingleScreenNotice(two, false), isFalse);
    // No answer from the platform: say nothing.
    expect(shouldShowSingleScreenNotice(const [], false), isFalse);
  });

  test('phone layout is saved and read back, landscape by default', () {
    expect(const AppConfig().phoneLayout, PhoneLayout.landscape);
    final c = const AppConfig().copyWith(phoneLayout: PhoneLayout.portrait);
    expect(
      AppConfig.decode(c.encodeForStorage()).phoneLayout,
      PhoneLayout.portrait,
    );
    expect(
      AppConfig.decode('{"phoneLayout":"bogus"}').phoneLayout,
      PhoneLayout.landscape,
    );
  });

  for (final locale in const [
    Locale('en', 'US'),
    Locale('es', 'ES'),
    Locale('fr', 'FR'),
    Locale('pt', 'BR'),
  ]) {
    testWidgets('notice renders in $locale on a phone', (tester) async {
      tester.view.physicalSize = const Size(2400, 1080);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: locale,
          home: const Scaffold(body: SingleScreenNotice()),
        ),
      );
      expect(find.text('phone_layout_portrait'.tr), findsOneWidget);
      expect(find.text('phone_layout_landscape'.tr), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
