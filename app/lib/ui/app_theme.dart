import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// The app's name as its own screens show it: debug builds install next to
/// the released app, so they say which one is open.
const appName = kDebugMode ? 'Hihou (Dev)' : 'Hihou';

/// Hihou look: the deep blue windows of Rudra no Hihou's own menus, with their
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
  static const kofiUrl = 'https://ko-fi.com/sebappz';
  static const websiteUrl = 'https://sebappz.com/';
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
    final base = (light ? ThemeData.light() : ThemeData.dark()).textTheme.apply(bodyColor: text, displayColor: text);
    final tt = base.copyWith(
      titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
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
        shape: rounded,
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

  static Future<void> openKofi() async {
    await launchUrl(Uri.parse(kofiUrl), mode: LaunchMode.externalApplication);
  }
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

/// The four face-button colors as small dots, a quiet brand mark.
class ButtonDots extends StatelessWidget {
  const ButtonDots({super.key, this.size = 8});
  final double size;

  @override
  Widget build(BuildContext context) {
    // Diamond, as on the controller: blue top, red right, yellow bottom,
    // green left.
    final box = size * 3.2;
    Widget at(Alignment a, Color c) => Align(
          alignment: a,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
        );
    return SizedBox(
      width: box,
      height: box,
      child: Stack(children: [
        at(Alignment.topCenter, Snes.blue),
        at(Alignment.centerRight, Snes.red),
        at(Alignment.bottomCenter, Snes.yellow),
        at(Alignment.centerLeft, Snes.green),
      ]),
    );
  }
}

/// App bar title: the brand mark and the name.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key, this.subtitle, this.compact = false});
  final String? subtitle;

  /// Smaller, for the library's slim app bar.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = Text(
      appName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (compact ? t.titleMedium : t.titleLarge)?.copyWith(letterSpacing: 0.5),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/branding/logo.png', height: compact ? 30 : 36),
        SizedBox(width: compact ? 10 : 12),
        // Only the longer debug name may need to shrink on a narrow screen.
        kDebugMode ? Flexible(child: name) : name,
        if (subtitle != null) ...[
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              subtitle!,
              overflow: TextOverflow.ellipsis,
              style: t.titleMedium?.copyWith(color: Snes.muted, fontWeight: FontWeight.w400),
            ),
          ),
        ],
      ],
    );
  }
}

/// Ko-fi donation button for app bars.
class KofiButton extends StatelessWidget {
  const KofiButton({super.key, this.compact = false});

  /// Smaller, for the library's slim app bar.
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Tooltip(
          message: 'kofi_tooltip'.tr,
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              visualDensity: compact ? VisualDensity.compact : null,
              textStyle: compact ? Theme.of(context).textTheme.labelMedium : null,
            ),
            onPressed: Snes.openKofi,
            icon: Icon(Icons.coffee_rounded, size: compact ? 16 : 18),
            label: Text('kofi'.tr),
          ),
        ),
      );
}

/// Small rounded tag (ZIP, PATCH, MSU-1, ...).
class InfoTag extends StatelessWidget {
  const InfoTag(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Snes.bg,
            letterSpacing: 0.4,
          ),
        ),
      );
}
