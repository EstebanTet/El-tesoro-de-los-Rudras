import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'bottom/bottom_main.dart';
import 'controls/controls_page.dart';
import 'controls/controls_service.dart';
import 'controls/controls_shortcuts.dart';
import 'core/display_bridge.dart';
import 'core/settings_service.dart';
import 'i18n/app_translations.dart';
import 'library/home_page.dart';
import 'library/library_controller.dart';
import 'settings/settings_binding.dart';
import 'settings/settings_page.dart';
import 'ui/app_theme.dart';

/// Top screen (main activity): opens the game; settings.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GetStorage.init();
  Get.put(DisplayBridge(), permanent: true);
  final settings = Get.put(SettingsService(), permanent: true);
  await settings.loadSecrets();
  await Get.find<DisplayBridge>().setPanelDisplay(settings.config.value.panelDisplayId);
  Snes.light = settings.config.value.lightTheme;
  Snes.pixelFont = true;
  Get.put(ControlsService(), permanent: true);

  await _ready(HomePage.cover);

  runApp(GetMaterialApp(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (_) => appName,
    translations: AppTranslations(),
    locale: AppLocales.fromTag(settings.config.value.menuTag),
    fallbackLocale: AppLocales.fallback,
    supportedLocales: AppLocales.supported,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: Snes.theme(),
    // Gamepad navigation with the user's button mapping.
    // The system bars are hidden (MainActivity), so app bars would touch the
    // top edge of the screen: keep a little room above them.
    builder: (_, child) => ColoredBox(
      color: Snes.light ? Snes.bg : HomePage.night,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ControlsShortcuts(child: child ?? const SizedBox.shrink()),
      ),
    ),
    initialRoute: '/',
    getPages: [
      GetPage(
          name: '/',
          page: () => const HomePage(),
          binding: BindingsBuilder.put(LibraryController.new)),
      GetPage(
          name: '/settings', page: () => const SettingsPage(), binding: SettingsBinding()),
      GetPage(
          name: '/controls', page: () => const ControlsPage(), binding: ControlsBinding()),
    ],
  ));
}

/// Decodes an image, so that the first frame has it already.
Future<void> _ready(ImageProvider image) {
  final done = Completer<void>();
  image.resolve(ImageConfiguration(bundle: rootBundle)).addListener(ImageStreamListener(
        (_, _) => done.isCompleted ? null : done.complete(),
        onError: (_, _) => done.isCompleted ? null : done.complete(),
      ));
  return done.future;
}

/// Bottom screen entry point, run by the second FlutterEngine that
/// `BottomScreenController.kt` attaches to the secondary display.
/// Must stay in main.dart (the default library the engine looks it up in).
@pragma('vm:entry-point')
Future<void> bottomScreenMain(List<String> args) => runBottomScreen(args);
