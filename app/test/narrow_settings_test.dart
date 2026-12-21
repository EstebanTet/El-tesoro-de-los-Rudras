import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// The backup card at the width it gets on a phone held upright (Settings
/// with its icon-only menu): the automatic backup button goes under its
/// text instead of squeezing it.
void main() {
  for (final locale in const [
    Locale('en', 'US'),
    Locale('es', 'ES'),
    Locale('fr', 'FR'),
    Locale('pt', 'BR'),
  ]) {
    testWidgets('backup card fits a phone in $locale', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.8125;
      addTearDown(tester.view.reset);
      addTearDown(Get.reset);
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: locale,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(84, 16, 16, 16),
              child: BackupSection(),
            ),
          ),
        ),
      );
      await tester.pump();
      final text = tester.getRect(find.text('backup_auto_desc'.tr));
      final button = tester.getRect(find.text('backup_auto_choose'.tr));
      expect(button.top, greaterThan(text.bottom));
      expect(tester.takeException(), isNull);
    });
  }
}
