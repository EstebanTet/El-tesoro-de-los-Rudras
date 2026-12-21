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
        'list' => {
            'available': true,
            'items': [
              {'id': 'bundled/a', 'name': 'Shader A', 'bundled': true},
              {'id': 'bundled/b', 'name': 'Shader B', 'bundled': true},
            ],
          },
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
    final graphics = find.text('graphics'.tr);
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(graphics);
    await tester.pumpAndSettle();
    expect(c.section.value, isNot(0));
    return c;
  }

  /// Stops the connection probe and lets its last request time out.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    Get.delete<SettingsController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> openList(WidgetTester tester) async {
    final list = find.byType(DropdownButton<String>);
    await tester.ensureVisible(list);
    await tester.pumpAndSettle();
    await tester.tap(list);
    await tester.pumpAndSettle();
  }

  testWidgets('a tap on the menu after closing the shader list opens that section',
      (tester) async {
    final c = await open(tester);
    await openList(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('dev_viewer'.tr));
    await tester.pumpAndSettle();
    expect(c.section.value, isNot(0));
    expect(find.text('dev_viewer'.tr), findsWidgets);
    await close(tester);
  });

  testWidgets('importing a shader stays in its section', (tester) async {
    final c = await open(tester);
    final before = c.section.value;
    await openList(tester);
    await tester.tap(find.text('shaders_other'.tr).last);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(c.config.shaderId, 'imported/x/c.slangp');
    expect(c.section.value, before);
    await close(tester);
  });
}
