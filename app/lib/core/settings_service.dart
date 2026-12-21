import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../i18n/app_translations.dart';
import '../ui/app_theme.dart';
import 'app_config.dart';
import 'display_bridge.dart';
import 'secret_store.dart';

/// Owns the persisted [AppConfig] (top engine only).
///
/// Plain settings go to get_storage; the RetroAchievements user name and web API key go
/// to [SecretStore] (Android Keystore) and are merged back in memory by
/// [loadSecrets].
class SettingsService extends GetxService {
  SettingsService({this.secrets = const SecretStore()});

  static const _key = 'config';

  final SecretStore secrets;
  final _box = GetStorage();
  String? _legacyKey;
  String? _legacyUser;
  late final Rx<AppConfig> config;

  @override
  void onInit() {
    super.onInit();
    final saved = _box.read<String>(_key);
    if (saved == null) {
      // First run: follow the system language when it is one of ours.
      final tag = AppLocales.tagOf(AppLocales.resolve(Get.deviceLocale));
      config = AppConfig(localeTag: tag).obs;
    } else {
      final c = AppConfig.decode(saved);
      // Values still in get_storage, to be moved into the Keystore.
      _legacyKey = c.raApiKey;
      _legacyUser = c.raUser;
      config = c
          .copyWith(localeTag: AppLocales.tagOf(AppLocales.fromTag(c.localeTag)))
          .obs;
    }
  }

  /// Reads the encrypted user name and key (moving old plain-text ones first). Call once
  /// at start-up, before the bottom screen is shown.
  Future<void> loadSecrets() async {
    var movedAll = true;
    Future<String?> valueOf(String name, String? plain) async {
      if (plain == null || plain.isEmpty) return secrets.read(name);
      movedAll = await secrets.write(name, plain) && movedAll;
      return plain;
    }

    final key = await valueOf(SecretStore.raApiKey, _legacyKey);
    final user = await valueOf(SecretStore.raUser, _legacyUser);
    final hadPlain = (_legacyKey?.isNotEmpty ?? false) || (_legacyUser?.isNotEmpty ?? false);
    _legacyKey = null;
    _legacyUser = null;
    config.value = config.value.withRetroAchievements(user, key);
    if (hadPlain && movedAll) await _box.write(_key, config.value.encodeForStorage());
  }

  Future<void> update(AppConfig next) async {
    final localeChanged = next.localeTag != config.value.localeTag;
    final themeChanged = next.lightTheme != config.value.lightTheme;
    final keyChanged = next.raApiKey != config.value.raApiKey;
    final userChanged = next.raUser != config.value.raUser;
    config.value = next;
    if (keyChanged) await secrets.write(SecretStore.raApiKey, next.raApiKey);
    if (userChanged) await secrets.write(SecretStore.raUser, next.raUser);
    await _box.write(_key, next.encodeForStorage());
    if (localeChanged) {
      await Get.updateLocale(AppLocales.fromTag(next.localeTag));
    }
    if (themeChanged) applyTheme(next.lightTheme);
    final display = Get.find<DisplayBridge>();
    await display.setPanelDisplay(next.panelDisplayId);
    await display.sendConfig(next);
  }
}

/// Switches the app between the dark and light colours and rebuilds it
/// (widgets read [Snes] colours directly).
void applyTheme(bool light, {bool amoled = false}) {
  Snes.light = light;
  final t = Snes.theme();
  Get.changeTheme(amoled && !light ? t.copyWith(scaffoldBackgroundColor: Colors.black) : t);
  Get.forceAppUpdate();
}
