import 'dart:convert';
import 'dart:io';

import 'package:dsnes/bottom/achievements_controller.dart';
import 'package:dsnes/bottom/top_crop_controller.dart';
import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/profiles/game_profile.dart';
import 'package:dsnes/profiles/profile_engine.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';

class _FakeBox extends Fake implements GetStorage {
  @override
  T? read<T>(String key) => null;
}

/// Aladdin in a level: the advanced view hides the game's HUD.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/emu');
  final hidden = <bool>[];

  setUp(() {
    hidden.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      hidden.add((call.arguments as Map)['hideBg'] != 0);
      return null;
    });
  });

  Future<(ProfileEngine, AchievementsController, TopCropController)> start(
      AppConfig config) async {
    final engine = ProfileEngine(await ProfileRegistry.load(), config);
    final ra = AchievementsController(engine);
    final crop = TopCropController(engine,
        achievements: ra, channel: channel, storage: _FakeBox())
      ..onInit();
    addTearDown(crop.onClose);
    engine.values['in_level'] = 1;
    engine.profile.value = GameProfile.fromJson(
        jsonDecode(File('assets/profiles/aladdin.json').readAsStringSync())
            as Map<String, dynamic>);
    return (engine, ra, crop);
  }

  final account = const AppConfig().withRetroAchievements('player', 'key');

  test('the HUD comes back while the achievements tab covers the panel', () async {
    final (_, ra, crop) = await start(account);
    await pumpEventQueue();
    expect(hidden.last, isTrue);

    ra.tab.value = BottomTab.achievements;
    await pumpEventQueue();
    expect(hidden.last, isFalse);
    expect(crop.enabled.value, isTrue, reason: "the player's choice is kept");

    ra.tab.value = BottomTab.panel;
    await pumpEventQueue();
    expect(hidden.last, isTrue);
  });

  test('removing the account with the tab open hides the HUD again', () async {
    final (engine, ra, _) = await start(account);
    ra.tab.value = BottomTab.achievements;
    await pumpEventQueue();
    expect(hidden.last, isFalse);

    engine.config.value = const AppConfig();
    await pumpEventQueue();
    expect(hidden.last, isTrue);
  });
}
