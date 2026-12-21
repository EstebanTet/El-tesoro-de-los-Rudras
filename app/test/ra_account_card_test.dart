import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/core/retroachievements/ra_login_channel.dart';
import 'package:dsnes/core/retroachievements/ra_login_result.dart';
import 'package:dsnes/core/retroachievements/ra_login_status.dart';
import 'package:dsnes/core/retroachievements/ra_models.dart';
import 'package:dsnes/core/settings_service.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/ra_emulator_login_card.dart';
import 'package:dsnes/settings/ra_login.dart';
import 'package:dsnes/settings/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

class _Channel implements RaLoginChannel {
  bool loggedIn = false;

  @override
  Future<RaLoginStatus> status() async => RaLoginStatus(loggedIn: loggedIn, user: loggedIn ? 'ana' : null);

  @override
  Future<RaLoginResult> login(String user, String password) async {
    loggedIn = true;
    return const RaLoginResult(ok: true);
  }

  @override
  Future<void> logout() async => loggedIn = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<(SettingsController, _Channel)> open(WidgetTester tester) async {
    addTearDown(Get.reset);
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      TestStorageFolder.handler(),
    );
    await tester.runAsync(GetStorage.init);
    Get.put(DisplayBridge());
    final settings = Get.put(SettingsService());
    await tester.runAsync(
      () => settings.update(const AppConfig(raUser: 'ana', raApiKey: 'key')),
    );
    final channel = _Channel();
    final c = Get.put(SettingsController(raLoginChannel: channel));
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const RaAccountCard(
                  profile: RaProfile(user: 'ana', totalPoints: 10, softcorePoints: 5),
                ),
                RaEmulatorLoginCard(login: c.emulatorLogin),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (c, channel);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    Get.delete<SettingsController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('without a login the card warns and the login card is below it', (tester) async {
    await open(tester);
    expect(find.text('ra_login_pending_tag'.tr), findsOneWidget);
    expect(find.text('ra_emu_title'.tr), findsOneWidget);
    expect(find.text('ra_emu_intro'.tr), findsOneWidget);
    await close(tester);
  });

  testWidgets('with the login done the warning is gone', (tester) async {
    final (c, channel) = await open(tester);
    channel.loggedIn = true;
    await c.refreshEmulatorLogin();
    await tester.pump();
    expect(c.emulatorLogin.loginPending, isFalse);
    expect(find.text('ra_login_pending_tag'.tr), findsNothing);
    await close(tester);
  });

  testWidgets('the log out button appears with the login and brings the warning back', (
    tester,
  ) async {
    final (c, channel) = await open(tester);
    expect(find.text('ra_emu_log_out'.tr), findsNothing);
    channel.loggedIn = true;
    await c.refreshEmulatorLogin();
    await tester.pump();
    expect(find.text('ra_emu_log_out'.tr), findsOneWidget);
    await tester.tap(find.text('ra_emu_log_out'.tr));
    await tester.pump();
    await tester.pump();
    expect(channel.loggedIn, isFalse);
    expect(find.text('ra_login_pending_tag'.tr), findsOneWidget);
    expect(find.text('ra_emu_log_out'.tr), findsNothing);
    await close(tester);
  });

  testWidgets('before the first answer there is no warning', (tester) async {
    addTearDown(Get.reset);
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      TestStorageFolder.handler(),
    );
    await tester.runAsync(GetStorage.init);
    Get.put(DisplayBridge());
    Get.put(SettingsService());
    final c = Get.put(SettingsController(raLoginChannel: _Channel()));
    expect(c.emulatorLogin.checked.value, isFalse);
    expect(c.emulatorLogin.loginPending, isFalse);
    await tester.pumpWidget(const SizedBox());
    Get.delete<SettingsController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the login form has the account user, locked, and a password', (tester) async {
    final (c, _) = await open(tester);
    expect(c.emulatorLogin.userLocked, isTrue);
    expect(c.emulatorLogin.userCtrl.text, 'ana');
    expect(find.byType(TextField), findsNWidgets(2));
    await close(tester);
  });

  testWidgets('signing in with the password ends the pending login', (tester) async {
    final (c, channel) = await open(tester);
    c.emulatorLogin.passwordCtrl.text = 'secret';
    await c.emulatorLogin.login();
    await tester.pump();
    expect(channel.loggedIn, isTrue);
    expect(c.emulatorLogin.loginPending, isFalse);
    await close(tester);
  });

  test('the terms are in every language and the old texts are gone', () {
    final translations = AppTranslations().keys;
    for (final locale in translations.keys) {
      expect(translations[locale]!.containsKey('ra_login_pending_tag'), isTrue, reason: locale);
      for (final old in [
        'ra_authenticated_tag',
        'ra_connected_tag',
        'ra_unlock_on',
        'ra_unlock_off_hint',
      ]) {
        expect(translations[locale]!.containsKey(old), isFalse, reason: '$locale keeps $old');
      }
    }
  });
}
