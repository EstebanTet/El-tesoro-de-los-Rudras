import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../core/app_config.dart';
import '../core/settings_service.dart' show applyTheme;
import '../i18n/app_translations.dart';
import '../profiles/game_profile.dart';
import '../profiles/profile_engine.dart';
import '../ui/app_theme.dart';
import 'achievements_controller.dart';
import 'bottom_page.dart';
import 'panel_idle_watch.dart';

/// Second FlutterEngine, shown on the bottom display by the native
/// `BottomScreenController`. It has its own isolate, so GetX, translations
/// and services are initialised again here; settings arrive as the first
/// entry-point argument and later as `config` calls on [channel].
Future<void> runBottomScreen(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.decode(args.isEmpty ? null : args.first);
  // One screen, upright: the panel sits inside the emulator, under the game.
  final inline = args.length > 1 && args[1] == 'inline';
  Snes.light = config.lightTheme;
  Snes.font = Snes.gameFont;
  final engine = Get.put(ProfileEngine(await GameProfile.load(), config), permanent: true);
  // Own storage file: the top isolate writes the default container.
  await GetStorage.init(AchievementsController.storageName);
  Get.put(AchievementsController(engine), permanent: true);

  const channel = MethodChannel('com.sebappz.dsnes/bottom');
  channel.setMethodCallHandler((call) async {
    if (call.method == 'config') {
      final next = AppConfig.decode(call.arguments as String?);
      final localeChanged = next.localeTag != engine.config.value.localeTag;
      final themeChanged = next.lightTheme != engine.config.value.lightTheme;
      engine.applyConfig(next);
      if (localeChanged) {
        await Get.updateLocale(AppLocales.fromTag(next.localeTag));
      }
      if (themeChanged) applyTheme(next.lightTheme);
    } else if (call.method == 'achievementUnlocked') {
      Get.find<AchievementsController>().onAchievementUnlocked();
    }
    return null;
  });
  Get.put(PanelIdleWatch(engine, channel), permanent: true);

  runApp(
    GetMaterialApp(
      debugShowCheckedModeBanner: false,
      translations: AppTranslations(),
      locale: AppLocales.fromTag(config.localeTag),
      fallbackLocale: AppLocales.fallback,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: Snes.theme(),
      builder: inline ? (_, child) => InlinePanelScale(child: child!) : null,
      home: const BottomPage(),
    ),
  );
}

/// Panels are laid out for a dual-screen handheld's lower screen, about
/// [referenceWidth] logical pixels wide. Inside a phone's emulator the area
/// is smaller: lay the panel out at that width, with the area's shape, and
/// scale it down to fit.
class InlinePanelScale extends StatelessWidget {
  const InlinePanelScale({super.key, required this.child});

  final Widget child;

  static const referenceWidth = 720.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    if (size.width <= 0 || size.height <= 0 || size.width >= referenceWidth) {
      return child;
    }
    final scale = size.width / referenceWidth;
    final logical = Size(referenceWidth, size.height / scale);
    return FittedBox(
      fit: BoxFit.contain,
      alignment: Alignment.topCenter,
      child: SizedBox.fromSize(
        size: logical,
        child: MediaQuery(
          data: mq.copyWith(size: logical, padding: EdgeInsets.zero),
          child: child,
        ),
      ),
    );
  }
}
