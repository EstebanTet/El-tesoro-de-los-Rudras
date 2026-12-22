import 'package:dsnes/bottom/achievements_controller.dart';
import 'package:dsnes/bottom/achievements_view.dart';
import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/memory/memory_source.dart';
import 'package:dsnes/core/retroachievements/ra_login_channel.dart';
import 'package:dsnes/core/retroachievements/ra_login_result.dart';
import 'package:dsnes/core/retroachievements/ra_login_status.dart';
import 'package:dsnes/core/retroachievements/ra_models.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/profile_engine.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/settings/ra_emulator_login_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

class _FakeChannel implements RaLoginChannel {
  _FakeChannel(this.result);

  RaLoginResult result;
  String? user;
  bool loggedIn = false;
  final passwordsSeen = <String>[];

  @override
  Future<RaLoginStatus> status() async =>
      RaLoginStatus(loggedIn: loggedIn, user: user);

  @override
  Future<RaLoginResult> login(String user, String password) async {
    passwordsSeen.add(password);
    if (result.ok) {
      loggedIn = true;
      this.user = user;
    }
    return result;
  }

  @override
  Future<void> logout() async {
    loggedIn = false;
    user = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RaLoginChannel', () {
    const channel = MethodChannel('com.sebappz.dsnes/ra');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('reads the status and the login result', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'status':
            return {'loggedIn': true, 'user': 'ana'};
          case 'login':
            expect(call.arguments, {'user': 'ana', 'password': 'pw'});
            return {'ok': false, 'error': 'ra_login_bad_credentials'};
        }
        return null;
      });
      const c = RaLoginChannel();
      final s = await c.status();
      expect(s.loggedIn, isTrue);
      expect(s.user, 'ana');
      final r = await c.login('ana', 'pw');
      expect(r.ok, isFalse);
      expect(r.error, 'ra_login_bad_credentials');
    });

    test('a missing channel reads as logged out and a server error', () async {
      const c = RaLoginChannel();
      expect((await c.status()).loggedIn, isFalse);
      expect((await c.login('a', 'b')).error, 'ra_error_server');
      await c.logout();
    });
  });

  group('RaEmulatorLoginController', () {
    test(
      'success connects, clears the password and reports the user',
      () async {
        final fake = _FakeChannel(const RaLoginResult(ok: true));
        String? reported;
        final c = RaEmulatorLoginController(
          channel: fake,
          onUserChanged: (u) => reported = u,
        );
        addTearDown(c.dispose);
        c.userCtrl.text = ' ana ';
        c.passwordCtrl.text = 'secret';
        await c.login();
        expect(fake.passwordsSeen, ['secret']);
        expect(c.passwordCtrl.text, isEmpty);
        expect(c.status.value.loggedIn, isTrue);
        expect(c.status.value.user, 'ana');
        expect(reported, 'ana');
        expect(c.error.value, isNull);
        expect(c.busy.value, isFalse);
      },
    );

    for (final key in const ['ra_login_bad_credentials', 'ra_error_network']) {
      test('failure $key shows the key and clears the password', () async {
        final fake = _FakeChannel(RaLoginResult(ok: false, error: key));
        final c = RaEmulatorLoginController(channel: fake);
        addTearDown(c.dispose);
        c.userCtrl.text = 'ana';
        c.passwordCtrl.text = 'wrong';
        await c.login();
        expect(c.error.value, key);
        expect(c.passwordCtrl.text, isEmpty);
        expect(c.status.value.loggedIn, isFalse);
      });
    }

    test('empty fields do not reach the channel', () async {
      final fake = _FakeChannel(const RaLoginResult(ok: true));
      final c = RaEmulatorLoginController(channel: fake);
      addTearDown(c.dispose);
      await c.login();
      expect(fake.passwordsSeen, isEmpty);
      expect(c.error.value, 'ra_login_bad_credentials');
    });

    test('logout disconnects', () async {
      final fake = _FakeChannel(const RaLoginResult(ok: true));
      final c = RaEmulatorLoginController(channel: fake);
      addTearDown(c.dispose);
      c.userCtrl.text = 'ana';
      c.passwordCtrl.text = 'pw';
      await c.login();
      await c.logout();
      expect(c.status.value.loggedIn, isFalse);
    });
  });

  group('achievements tab', () {
    late GameProfile profile;

    setUpAll(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            TestStorageFolder.handler(),
          );
      await GetStorage.init(AchievementsController.storageName);
      profile = await GameProfile.load();
    });
    tearDown(Get.reset);

    Future<AchievementsController> open(
      WidgetTester tester, {
      required bool loggedIn,
    }) async {
      final engine = ProfileEngine(profile, const AppConfig());
      engine.status.value = const CoreStatus(state: CoreState.playing, gameName: 'Rudra no Hihou');
      final fake = _FakeChannel(const RaLoginResult(ok: true))
        ..loggedIn = loggedIn;
      final c = AchievementsController(engine, loginChannel: fake);
      Get.put(c);
      c.progress.value = const RaGameProgress(
        id: 1,
        title: 'Game',
        achievements: [],
      );
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('en', 'US'),
          home: const Scaffold(body: AchievementsView()),
        ),
      );
      await tester.pump();
      return c;
    }

    testWidgets('the tab asks for a login without one', (tester) async {
      final c = await open(tester, loggedIn: false);
      expect(c.needsEmulatorLogin, isTrue);
      expect(find.text('ra_emu_sign_in'.tr), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
    });

    testWidgets('the login form goes away when signed in', (tester) async {
      final c = await open(tester, loggedIn: true);
      expect(c.needsEmulatorLogin, isFalse);
      expect(find.text('ra_emu_sign_in'.tr), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
