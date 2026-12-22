import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/core/settings_service.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/settings_controller.dart';
import 'package:dsnes/settings/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

/// Wide Settings: the left menu opens the section it gives the focus to, so
/// the focus must not fall on its first row when a control goes away.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const shaders = MethodChannel('com.sebappz.dsnes/shaders');

  Future<SettingsController> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2.3;
    addTearDown(tester.view.reset);
    addTearDown(Get.reset);
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        TestStorageFolder.handler());
    messenger.setMockMethodCallHandler(
      shaders,
      (call) async => switch (call.method) {
        // The folder picker stays open for a while.
        'import' => await Future.delayed(const Duration(seconds: 1), () => {
              'presets': ['imported/x/c.slangp'],
            }),
        'setCustom' => true,
        _ => null,
      },
    );
    await tester.runAsync(GetStorage.init);
    Get.put(DisplayBridge());
    Get.put(SettingsService());
    final c = Get.put(SettingsController());
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('en', 'US'),
      home: const SettingsPage(),
    ));
    await tester.pump();
    final section = find.text('game'.tr);
    await tester.tap(section.first);
    await tester.pumpAndSettle();
    expect(c.section.value, isNot(0));
    return c;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    Get.delete<SettingsController>(force: true);
  }

  testWidgets('importing a shader stays in its section', (tester) async {
    final c = await open(tester);
    final before = c.section.value;
    final add = find.text('shaders_other'.tr);
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(c.config.shaderId, 'imported/x/c.slangp');
    expect(c.section.value, before);
    await close(tester);
  });
}
