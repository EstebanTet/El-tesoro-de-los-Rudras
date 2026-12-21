import 'dart:convert';
import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/core/retroachievements/ra_login_channel.dart';
import 'package:dsnes/core/retroachievements/ra_login_result.dart';
import 'package:dsnes/core/retroachievements/ra_login_status.dart';
import 'package:dsnes/core/settings_service.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/ra_emulator_login_card.dart';
import 'package:dsnes/settings/ra_emulator_login_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

class _Channel implements RaLoginChannel {
  String? seenUser;

  @override
  Future<RaLoginStatus> status() async => const RaLoginStatus(loggedIn: false);

  @override
  Future<RaLoginResult> login(String user, String password) async {
    seenUser = user;
    return const RaLoginResult(ok: true);
  }

  @override
  Future<void> logout() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const secretsChannel = MethodChannel('com.sebappz.dsnes/secrets');

  group('the user name is kept in the Keystore', () {
    final vault = <String, String>{};

    setUp(() async {
      vault.clear();
      messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          TestStorageFolder.handler());
      messenger.setMockMethodCallHandler(secretsChannel, (call) async {
        final name = call.arguments['name'] as String;
        if (call.method == 'get') return vault[name];
        final value = call.arguments['value'] as String?;
        if (value == null || value.isEmpty) {
          vault.remove(name);
        } else {
          vault[name] = value;
        }
        return true;
      });
      await GetStorage.init();
      await GetStorage().erase();
      Get.put(DisplayBridge());
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(secretsChannel, null);
      Get.reset();
    });

    test('an old plain-text user name moves into the Keystore and out of storage', () async {
      await GetStorage().write(
          'config',
          jsonEncode(const AppConfig().withRetroAchievements('player', 'key').toJson()));
      final service = Get.put(SettingsService());
      await service.loadSecrets();
      expect(vault['ra_user'], 'player');
      expect(vault['ra_api_key'], 'key');
      expect(service.config.value.raUser, 'player');
      expect(GetStorage().read<String>('config'), isNot(contains('player')));
    });

    test('a saved account is read back from the Keystore', () async {
      vault['ra_user'] = 'player';
      vault['ra_api_key'] = 'key';
      final service = Get.put(SettingsService());
      await service.loadSecrets();
      expect(service.config.value.hasRetroAchievements, isTrue);
      expect(service.config.value.raUser, 'player');
    });
  });

  testWidgets('the game form shows the account user name, locked', (tester) async {
    final channel = _Channel();
    final c = RaEmulatorLoginController(
      channel: channel,
      fixedUser: () => 'player',
    );
    addTearDown(c.dispose);
    await c.refresh();
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('en', 'US'),
      home: Scaffold(body: SingleChildScrollView(child: RaEmulatorLoginCard(login: c))),
    ));
    final user = tester.widget<TextField>(find.byType(TextField).first);
    expect(user.enabled, isFalse);
    expect(user.controller?.text, 'player');
    c.passwordCtrl.text = 'pw';
    await c.login();
    expect(channel.seenUser, 'player');
  });
}
