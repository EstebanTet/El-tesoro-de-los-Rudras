import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// The app's name as its own screens show it: debug builds install next to
/// the released app, so they say which one is open.
const appName = kDebugMode ? 'El Tesoro de los Rudras (Dev)' : 'El Tesoro de los Rudras';

/// The app's look: the deep blue windows of the game's own menus, with their
/// pale frame and olive stone (see [GameWindow]). The Android menus use the
/// same colours (GameStyle.kt).
///
/// The blue is the default; [light] switches the neutral colours to a light variant.
/// Width (logical px) under which a settings card is too narrow to keep a
/// control beside its label: a phone held upright.
const double narrowSettingsWidth = 360;

abstract final class Snes {
  /// Set from `AppConfig.lightTheme` before building; after a change the app
  /// is rebuilt (`Get.forceAppUpdate`), since widgets read these directly.
  static bool light = false;

  /// The lower panel's pixel letters, like those of the game; the settings keep the system's.
  static bool pixelFont = false;

  /// Letters of the panel's titles, tabs and names. They are as wide as tall: a smaller size.
  static TextStyle? _heading(TextStyle? style, FontWeight weight) => pixelFont
      ? style?.copyWith(fontFamily: 'TitulosPixel', fontSize: (style.fontSize ?? 14) * 0.65, fontWeight: FontWeight.w400)
      : style?.copyWith(fontWeight: weight);

  // Shell.
  static Color get bg => light ? const Color(0xFFF3F2F7) : const Color(0xFF05052E);
  static Color get surface => light ? const Color(0xFFFFFFFF) : const Color(0xFF16104F);
  static Color get surfaceHigh => light ? const Color(0xFFE9E7F0) : const Color(0xFF251B70);
  static Color get edge => light ? const Color(0xFFD3D0DC) : const Color(0xFF6E6C8C);
  /// Chosen things, as the pale gold of the game's frames.
  static const gold = Color(0xFFF2D45C);
  static const shell = Color(0xFFD5D3DC);

  // US buttons.
  static const purple = Color(0xFF5A4FD6);

  /// Accent for text and outlines: lavender on dark, a deep purple on light.
  static Color get lavender => light ? const Color(0xFF5346B8) : const Color(0xFF8CCBFF);

  // Face buttons.
  static const red = Color(0xFFE5484D);
  static const yellow = Color(0xFFF5C02E);
  static const green = Color(0xFF3DBA6A);
  static const blue = Color(0xFF4C7EE8);

  static Color get text => light ? const Color(0xFF1C1A22) : const Color(0xFFF4F4FA);
  static Color get muted => light ? const Color(0xFF666274) : const Color(0xFFB4B6D6);

  static const radius = 6.0;
  static const translationUrl = 'https://www.romhacking.net/translations/2207/';
  static const englishUrl = 'https://aeongenesis.net/projects/rnh';
  /// Whose work this app uses, besides the translations and DSnes: name, author and page.
  static const credits = [
    ('bsnes', 'Near', 'https://github.com/bsnes-emu/bsnes'),
    ('bsnes-hd', 'DerKoun', 'https://github.com/DerKoun/bsnes-hd'),
    ('librashader', 'SnowflakePowered', 'https://github.com/SnowflakePowered/librashader'),
    ('slang-shaders', 'libretro', 'https://github.com/libretro/slang-shaders'),
    ('rcheevos', 'RetroAchievements', 'https://github.com/RetroAchievements/rcheevos'),
    ('libretro-database', 'libretro', 'https://github.com/libretro/libretro-database'),
    ('Press Start 2P', 'CodeMan38', 'https://fonts.google.com/specimen/Press+Start+2P'),
    ('Pixelify Sans', 'Stefie Justprince', 'https://fonts.google.com/specimen/Pixelify+Sans'),
  ];
  static const portUrl = 'https://github.com/EstebanTet/El-tesoro-de-los-Rudras';
  static const repoUrl = 'https://github.com/zhelon/DSnes';

  /// Rounded card surface with a thin border.
  static BoxDecoration panel({
    Color? color,
    Color? border,
    double width = 1,
  }) =>
      BoxDecoration(
        color: color ?? surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border ?? edge, width: width),
      );

  static ThemeData theme() {
    final font = pixelFont ? 'PixelifySans' : null;
    final scheme = (light ? ColorScheme.light : ColorScheme.dark)(
      primary: purple,
      onPrimary: Colors.white,
      primaryContainer: light ? const Color(0xFFE2DEFA) : const Color(0xFF3B3378),
      onPrimaryContainer: light ? const Color(0xFF2E2570) : lavender,
      secondary: lavender,
      onSecondary: bg,
      tertiary: yellow,
      error: red,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHigh,
      outline: edge,
      outlineVariant: edge,
    );
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(100));
    final base = (light ? ThemeData.light() : ThemeData.dark()).textTheme
        .apply(bodyColor: text, displayColor: text, fontFamily: font);
    final tt = base.copyWith(
      titleLarge: _heading(base.titleLarge, FontWeight.w700),
      titleMedium: _heading(base.titleMedium, FontWeight.w600),
      titleSmall: _heading(base.titleSmall, FontWeight.w600),
      labelLarge: _heading(base.labelLarge, FontWeight.w600),
      bodySmall: base.bodySmall?.copyWith(color: muted),
    );
    final buttonShape = WidgetStatePropertyAll<OutlinedBorder>(pill);
    const buttonPadding =
        WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 14));
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: edge),
    );
    return ThemeData(
      fontFamily: font,
      useMaterial3: true,
      brightness: light ? Brightness.light : Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      textTheme: tt,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: tt.titleLarge,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: light ? purple : gold,
        indicatorColor: light ? purple : gold,
        unselectedLabelColor: text,
        dividerColor: edge,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: rounded.copyWith(side: BorderSide(color: edge)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(shape: buttonShape, padding: buttonPadding),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: buttonShape,
          padding: buttonPadding,
          side: WidgetStatePropertyAll(BorderSide(color: lavender)),
          foregroundColor: WidgetStatePropertyAll(lavender),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: buttonShape,
          foregroundColor: WidgetStatePropertyAll(lavender),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: pill,
        side: BorderSide(color: edge),
        backgroundColor: surface,
        selectedColor: const Color(0xFF3B3378),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: tt.bodyMedium?.copyWith(color: muted),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: lavender, width: 2)),
      ),
      dialogTheme: DialogThemeData(backgroundColor: surface, shape: rounded),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface,
        contentTextStyle: tt.bodyMedium?.copyWith(color: text),
        shape: rounded.copyWith(side: BorderSide(color: edge)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(shape: buttonShape),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : muted),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? purple : surfaceHigh),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: lavender),
      dividerColor: edge,
      focusColor: lavender.withValues(alpha: 0.25),
    );
  }

  static Future<void> open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

}

/// A window of the game's menus: deep blue in a pale bevelled frame, on olive
/// stone. Drawn here; nothing is taken from the game. Plain in the light theme.
class GameWindow extends StatelessWidget {
  const GameWindow({super.key, required this.child});
  final Widget child;

  static const frame = Color(0xFFC5C5B5);
  static const frameDark = Color(0xFF4A4636);

  @override
  Widget build(BuildContext context) {
    if (Snes.light) return child;
    Widget ring(Color color, double width, Widget inside) => DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          child: Padding(padding: EdgeInsets.all(width), child: inside),
        );
    return CustomPaint(
      painter: const _Stone(),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ring(
          frameDark,
          1,
          ring(
            frame,
            2,
            ring(
              frameDark,
              1,
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF05052E), Color(0xFF21137A)],
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stone with a slanted weave.
class _Stone extends CustomPainter {
  const _Stone();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF6B6B42));
    final dark = Paint()
      ..color = const Color(0xFF5B532A)
      ..strokeWidth = 2;
    final pale = Paint()
      ..color = const Color(0xFF85845A)
      ..strokeWidth = 1;
    for (var x = -size.height; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), dark);
      canvas.drawLine(Offset(x + 2, 0), Offset(x + 2 + size.height, size.height), pale);
    }
  }

  @override
  bool shouldRepaint(_Stone old) => false;
}

/// App bar title: the brand mark and the page.
class AppTitle extends StatelessWidget {
  const AppTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/branding/logo.webp', height: 36),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(letterSpacing: 0.5),
          ),
        ),
      ],
    );
  }
}

/// A message in the app's purple, like its chips and selected items.
void appSnack(String title, String message, IconData icon) => Get.snackbar(
      title,
      message,
      icon: Icon(icon, color: Snes.lavender, size: 28),
      backgroundColor: Snes.light ? const Color(0xFFE2DEFA) : const Color(0xFF3B3378),
      colorText: Snes.light ? const Color(0xFF2E2570) : Snes.lavender,
      borderRadius: 16,
      margin: const EdgeInsets.all(16),
      maxWidth: 560,
    );
