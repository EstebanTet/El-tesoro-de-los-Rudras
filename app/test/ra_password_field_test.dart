import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/core/retroachievements/ra_login_channel.dart';
import 'package:dsnes/core/retroachievements/ra_login_result.dart';
import 'package:dsnes/core/retroachievements/ra_login_status.dart';
import 'package:dsnes/core/settings_service.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/ra_login.dart';
import 'package:dsnes/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

class _FakeChannel implements RaLoginChannel {
  int logouts = 0;

  @override
  Future<RaLoginStatus> status() async => const RaLoginStatus(loggedIn: false);

  @override
  Future<RaLoginResult> login(String user, String password) async =>
      const RaLoginResult(ok: true);

  @override
  Future<void> logout() async => logouts++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<(SettingsController, _FakeChannel)> open(WidgetTester tester) async {
    addTearDown(Get.reset);
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        TestStorageFolder.handler());
    await tester.runAsync(GetStorage.init);
    Get.put(DisplayBridge());
    Get.put(SettingsService());
    final channel = _FakeChannel();
    final c = Get.put(SettingsController(raLoginChannel: channel));
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('en', 'US'),
      home: const Scaffold(body: SingleChildScrollView(child: RaLoginForm())),
    ));
    await tester.pump();
    return (c, channel);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    Get.delete<SettingsController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('the optional password comes after the user and the API key',
      (tester) async {
    await open(tester);
    final labels = tester
        .widgetList<TextField>(find.byType(TextField))
        .map((f) => f.decoration?.labelText)
        .toList();
    expect(labels, [
      '* ${'ra_username'.tr}',
      '* ${'ra_api_key'.tr}',
      'ra_password_optional'.tr,
    ]);
    await close(tester);
  });

  testWidgets('removing the account clears the password and signs the emulator out',
      (tester) async {
    final (c, channel) = await open(tester);
    c.raPasswordCtrl.text = 'secret';
    await tester.runAsync(c.clearRetroAchievements);
    expect(c.raPasswordCtrl.text, isEmpty);
    expect(channel.logouts, 1);
    await close(tester);
  });
}
