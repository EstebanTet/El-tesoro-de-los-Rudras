import 'package:dsnes/bottom/achievements_controller.dart';
import 'package:dsnes/bottom/achievements_view.dart';
import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/memory/in_app_emu_source.dart';
import 'package:dsnes/core/memory/retroarch_protocol.dart';
import 'package:dsnes/core/retroachievements/ra_client.dart';
import 'package:dsnes/core/retroachievements/ra_login_channel.dart';
import 'package:dsnes/core/retroachievements/ra_login_result.dart';
import 'package:dsnes/core/retroachievements/ra_login_status.dart';
import 'package:dsnes/core/retroachievements/ra_models.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/profile_engine.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

class _SignedIn implements RaLoginChannel {
  @override
  Future<RaLoginStatus> status() async => const RaLoginStatus(loggedIn: true, user: 'ana');

  @override
  Future<RaLoginResult> login(String user, String password) async => const RaLoginResult(ok: true);

  @override
  Future<void> logout() async {}
}

void main() {
  const supported = RaGameListEntry(1, 'Super Metroid', 69, ['aaa']);

  group('isUnsupportedVersion', () {
    test('a known hash that is not supported, with the game found by name', () {
      expect(RaClient.isUnsupportedVersion('bbb', null, supported), isTrue);
    });

    test('a supported hash is not', () {
      expect(RaClient.isUnsupportedVersion('aaa', supported, supported), isFalse);
    });

    test('an unknown hash proves nothing', () {
      expect(RaClient.isUnsupportedVersion(null, null, supported), isFalse);
      expect(RaClient.isUnsupportedVersion('', null, supported), isFalse);
    });

    test('a game that is not on the site at all is not', () {
      expect(RaClient.isUnsupportedVersion('bbb', null, null), isFalse);
    });
  });

  group('achievements tab', () {
    late ProfileRegistry registry;

    setUpAll(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        TestStorageFolder.handler(),
      );
      await GetStorage.init(AchievementsController.storageName);
      registry = await ProfileRegistry.load();
    });
    tearDown(Get.reset);

    Future<void> open(WidgetTester tester, {required bool unsupported}) async {
      final engine = ProfileEngine(registry, const AppConfig());
      engine.readMethod.value = InAppEmuSource.method;
      final c = AchievementsController(engine, loginChannel: _SignedIn());
      Get.put(c);
      await c.refreshLogin();
      c.progress.value = const RaGameProgress(id: 1, title: 'Game', achievements: []);
      c.unsupportedVersion.value = unsupported;
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('en', 'US'),
          home: const Scaffold(body: AchievementsView()),
        ),
      );
      await tester.pump();
    }

    testWidgets('explains an unsupported version and still shows the list', (tester) async {
      await open(tester, unsupported: true);
      expect(find.text('ra_unsupported_title'.tr), findsOneWidget);
      expect(find.text('ra_unsupported_body'.tr), findsOneWidget);
      expect(find.text('Game'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
    });

    testWidgets('shows no explanation for a supported version', (tester) async {
      await open(tester, unsupported: false);
      expect(find.text('ra_unsupported_title'.tr), findsNothing);
      expect(find.text('Game'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);
    });

    test('the list of an unsupported version is not read again', () async {
      var calls = 0;
      final engine = ProfileEngine(
        registry,
        const AppConfig(raUser: 'ana', raApiKey: 'key'),
      );
      final c = AchievementsController(
        engine,
        loginChannel: _SignedIn(),
        clientFor: (config) => RaClient(
          user: 'ana',
          apiKey: 'key',
          get: (url) async {
            ++calls;
            return (500, '');
          },
        ),
      );
      Get.put(c);
      engine.status.value = const CoreStatus(
        state: CoreState.playing,
        gameName: 'Super Metroid (Europe)',
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final before = calls;
      expect(before, greaterThan(0));

      c.progress.value = const RaGameProgress(id: 1, title: 'Game', achievements: []);
      c.unsupportedVersion.value = true;
      await c.refresh();
      expect(calls, before);

      c.unsupportedVersion.value = false;
      await c.refresh();
      expect(calls, greaterThan(before));
    });
  });

  test('the explanation exists in every language', () {
    final translations = AppTranslations().keys;
    for (final locale in translations.keys) {
      for (final key in ['ra_unsupported_title', 'ra_unsupported_body']) {
        expect(translations[locale]!.containsKey(key), isTrue, reason: '$locale lacks $key');
      }
    }
  });
}
