import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'bottom/bottom_main.dart';
import 'controls/controls_page.dart';
import 'controls/controls_service.dart';
import 'controls/controls_shortcuts.dart';
import 'controls/touch_layout_page.dart';
import 'core/display_bridge.dart';
import 'core/settings_service.dart';
import 'core/update_service.dart';
import 'i18n/app_translations.dart';
import 'library/cover_service.dart';
import 'library/library_binding.dart';
import 'library/library_bridge.dart';
import 'library/library_controller.dart';
import 'library/library_page.dart';
import 'profiles/profile_registry.dart';
import 'settings/settings_binding.dart';
import 'settings/settings_page.dart';
import 'ui/app_theme.dart';
import 'ui/single_screen_notice.dart';
import 'ui/update_dialog.dart';

/// Top screen (main activity): game library, settings.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GetStorage.init();
  Get.put(DisplayBridge(), permanent: true);
  final settings = Get.put(SettingsService(), permanent: true);
  await settings.loadSecrets();
  await Get.find<DisplayBridge>().setPanelDisplay(settings.config.value.panelDisplayId);
  Snes.light = settings.config.value.lightTheme;
  // The library marks compatible games with the same profiles the bottom
  // screen uses.
  Get.put(await ProfileRegistry.load(), permanent: true);
  Get.put(CoverService(), permanent: true);
  LibraryController.startedWithRom = await const LibraryBridge().hasOpenedRom();
  Get.put(ControlsService(), permanent: true);
  final updates = Get.put(UpdateService(), permanent: true);
  updates.loadVersion();

  runApp(GetMaterialApp(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (_) => appName,
    translations: AppTranslations(),
    locale: AppLocales.fromTag(settings.config.value.localeTag),
    fallbackLocale: AppLocales.fallback,
    supportedLocales: AppLocales.supported,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: Snes.theme(),
    // Gamepad navigation with the user's button mapping.
    // The system bars are hidden (MainActivity), so app bars would touch the
    // top edge of the screen: keep a little room above them.
    builder: (_, child) => ColoredBox(
      color: Snes.bg,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ControlsShortcuts(child: child ?? const SizedBox.shrink()),
      ),
    ),
    initialRoute: '/',
    getPages: [
      GetPage(name: '/', page: () => const LibraryPage(), binding: LibraryBinding()),
      GetPage(
          name: '/settings', page: () => const SettingsPage(), binding: SettingsBinding()),
      GetPage(
          name: '/controls', page: () => const ControlsPage(), binding: ControlsBinding()),
      GetPage(
          name: '/controls/layout',
          page: () => const TouchLayoutPage(),
          binding: TouchLayoutBinding()),
    ],
  ));

  // One screen (a phone): say once what works there, then the update check.
  maybeShowSingleScreenNotice().whenComplete(() {
    // A newer release on GitHub: say so once per start.
    if (!UpdateService.enabled) return;
    updates.check().then((_) {
      final r = updates.available.value;
      if (r != null) showUpdateDialog(r);
    });
  });
}

/// Bottom screen entry point, run by the second FlutterEngine that
/// `BottomScreenController.kt` attaches to the secondary display.
/// Must stay in main.dart (the default library the engine looks it up in).
@pragma('vm:entry-point')
Future<void> bottomScreenMain(List<String> args) => runBottomScreen(args);
