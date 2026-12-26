import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

import 'core/app_config.dart';
import 'desktop/channels.dart';
import 'desktop/game.dart';
import 'desktop/screen.dart';
import 'desktop/store.dart';
import 'i18n/app_translations.dart';
import 'profiles/game_profile.dart';
import 'profiles/profile_engine.dart';
import 'ui/app_theme.dart';

/// The app for Linux (SteamOS): one screen and a gamepad. See docs/NOTAS.md.
Future<void> main() async {
  final game = Game(Places.usual());
  DesktopBinding(game.answers);
  FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  Snes.pixelFont = true;
  game.version = '${(jsonDecode(await rootBundle.loadString('version.json')) as Map)['version']}';
  Get.put(ProfileEngine(await GameProfile.load(), const AppConfig()), permanent: true);
  runApp(GetMaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    navigatorKey: game.navigator,
    translations: _Words(),
    locale: AppLocales.resolve(WidgetsBinding.instance.platformDispatcher.locale),
    fallbackLocale: AppLocales.fallback,
    supportedLocales: AppLocales.supported,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: Snes.theme(),
    builder: (_, child) => GameScreen(game, panel: child!),
    home: PanelPage(game),
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) => game.open());
}

/// Where Android's words speak of touching the screen, those for a gamepad: they have the same name after "pc_".
class _Words extends AppTranslations {
  @override
  Map<String, Map<String, String>> get keys => {
        for (final MapEntry(key: language, value: words) in super.keys.entries)
          language: {
            ...words,
            for (final MapEntry(:key, :value) in words.entries)
              if (key.startsWith('pc_rudra_')) key.substring(3): value,
          },
      };
}
