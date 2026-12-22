import 'dart:convert';

/// Settings shared by both Flutter engines. The top engine owns and persists
/// them; the bottom engine receives a copy (entry-point args at start, then
/// `config` messages through the native relay).
class AppConfig {
  const AppConfig({
    this.pollHz = 10,
    this.localeTag = 'en_US',
    this.lightTheme = false,
    this.displayMode = DisplayMode.service,
    this.romTreeUri,
    this.romFolderLabel,
    this.autoShowBottom = true,
    this.panelDisplayId = autoPanelDisplay,
    this.phoneLayout = PhoneLayout.portrait,
    this.fastForwardSound = FastForwardSound.low,
    this.touchDiagonals = true,
    this.shaderEnabled = false,
    this.shaderId,
    this.shaderBottom = false,
    this.portraitGameTop,
    this.portraitPadTop,
    this.raUser,
    this.raApiKey,
  });

  final int pollHz;

  /// `languageCode_countryCode`, one of [AppLocales.supported].
  final String localeTag;

  /// Light colours instead of the default dark ones (AMOLED).
  final bool lightTheme;

  /// On-screen D-pad: arrows between the directions, and wider diagonals
  /// (for motions like down, down-forward, forward in fighting games).
  final bool touchDiagonals;

  /// Phone held upright, built-in emulator: tops of the picture and of the
  /// on-screen pad as fractions of the screen height, set in Settings →
  /// Controls → Adjust position. null: the default layout.
  final double? portraitGameTop;
  final double? portraitPadTop;

  final DisplayMode displayMode;

  /// ROM folder chosen with the system folder picker (persisted SAF grant).
  final String? romTreeUri;

  /// Name of the folder, to show it.
  final String? romFolderLabel;

  /// Show the bottom screen when the game starts.
  final bool autoShowBottom;

  /// Android display id for the panel, or [autoPanelDisplay] for the display
  /// that is not the main one. The game goes on another display: the main one,
  /// or with the panel there, the other one (devices whose main display is
  /// the lower one).
  final int panelDisplayId;

  /// Phones with one screen: how the built-in emulator shows a game.
  final PhoneLayout phoneLayout;

  /// Built-in emulator: how loud the game is while fast-forwarding.
  final FastForwardSound fastForwardSound;

  /// [panelDisplayId] value that lets the app pick the panel's display.
  static const autoPanelDisplay = -1;

  /// Android's main display (`Display.DEFAULT_DISPLAY`).
  static const mainDisplay = 0;

  /// RetroAchievements username and web API key, used to read progress. The
  /// built-in emulator's login (user and token) is kept natively in the
  /// encrypted SecretStore; a password is never stored here.
  final String? raUser;
  final String? raApiKey;

  bool get hasRetroAchievements =>
      (raUser?.isNotEmpty ?? false) && (raApiKey?.isNotEmpty ?? false);

  /// Built-in emulator: run a shader preset over the picture (off by default).
  final bool shaderEnabled;

  /// Chosen preset (an id from `ShaderCatalogBridge.list`); kept while the switch is off.
  final String? shaderId;

  /// With a shader on, also shade the bottom (companion) screen's pictures.
  final bool shaderBottom;

  static const minPollHz = 1;
  static const maxPollHz = 30;

  AppConfig copyWith({
    int? pollHz,
    String? localeTag,
    bool? lightTheme,
    bool? touchDiagonals,
    bool? shaderEnabled,
    String? shaderId,
    bool clearShaderId = false,
    bool? shaderBottom,
    double? portraitGameTop,
    double? portraitPadTop,
    DisplayMode? displayMode,
    String? romTreeUri,
    String? romFolderLabel,
    bool? autoShowBottom,
    int? panelDisplayId,
    PhoneLayout? phoneLayout,
    FastForwardSound? fastForwardSound,
  }) =>
      AppConfig(
        pollHz: pollHz ?? this.pollHz,
        localeTag: localeTag ?? this.localeTag,
        lightTheme: lightTheme ?? this.lightTheme,
        touchDiagonals: touchDiagonals ?? this.touchDiagonals,
        shaderEnabled: shaderEnabled ?? this.shaderEnabled,
        shaderId: clearShaderId ? null : shaderId ?? this.shaderId,
        shaderBottom: shaderBottom ?? this.shaderBottom,
        portraitGameTop: portraitGameTop ?? this.portraitGameTop,
        portraitPadTop: portraitPadTop ?? this.portraitPadTop,
        displayMode: displayMode ?? this.displayMode,
        romTreeUri: romTreeUri ?? this.romTreeUri,
        romFolderLabel: romFolderLabel ?? this.romFolderLabel,
        autoShowBottom: autoShowBottom ?? this.autoShowBottom,
        panelDisplayId: panelDisplayId ?? this.panelDisplayId,
        phoneLayout: phoneLayout ?? this.phoneLayout,
        fastForwardSound: fastForwardSound ?? this.fastForwardSound,
        raUser: raUser,
        raApiKey: raApiKey,
      );

  /// Sets or clears (null/empty) the RetroAchievements account.
  AppConfig withRetroAchievements(String? user, String? apiKey) =>
      AppConfig.fromJson({
        ...toJson(),
        'raUser': (user?.trim().isEmpty ?? true) ? null : user!.trim(),
        'raApiKey': (apiKey?.trim().isEmpty ?? true) ? null : apiKey!.trim(),
      });

  /// Changes the ROM folder; [label] may be null, which [copyWith] cannot express.
  AppConfig withRomFolder({
    required String uri,
    required String? label,
  }) =>
      AppConfig.fromJson({
        ...toJson(),
        'romTreeUri': uri,
        'romFolderLabel': label,
      });

  /// Back to the default upright layout (picture and pad).
  AppConfig withDefaultPortraitLayout() =>
      AppConfig.fromJson({...toJson(), 'portraitGameTop': null, 'portraitPadTop': null});

  Map<String, dynamic> toJson() => {
        'pollHz': pollHz,
        'locale': localeTag,
        'lightTheme': lightTheme,
        'touchDiagonals': touchDiagonals,
        'shaderEnabled': shaderEnabled,
        'shaderId': shaderId,
        'shaderBottom': shaderBottom,
        'portraitGameTop': portraitGameTop,
        'portraitPadTop': portraitPadTop,
        'displayMode': displayMode.name,
        'romTreeUri': romTreeUri,
        'romFolderLabel': romFolderLabel,
        'autoShowBottom': autoShowBottom,
        'panelDisplayId': panelDisplayId,
        'phoneLayout': phoneLayout.name,
        'fastForwardSound': fastForwardSound.name,
        'raUser': raUser,
        'raApiKey': raApiKey,
      };

  /// A stored fraction of the screen height, or null if missing or bad.
  static double? _fraction(Object? v) {
    final d = (v as num?)?.toDouble();
    return d == null || d.isNaN || d < 0 || d > 1 ? null : d;
  }

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    const d = AppConfig();
    return AppConfig(
      pollHz: ((j['pollHz'] as num?)?.toInt() ?? d.pollHz)
          .clamp(minPollHz, maxPollHz),
      localeTag: j['locale'] as String? ?? d.localeTag,
      lightTheme: j['lightTheme'] as bool? ?? d.lightTheme,
      touchDiagonals: j['touchDiagonals'] as bool? ?? d.touchDiagonals,
      shaderEnabled: j['shaderEnabled'] as bool? ?? d.shaderEnabled,
      shaderId: j['shaderId'] as String?,
      shaderBottom: j['shaderBottom'] as bool? ?? d.shaderBottom,
      portraitGameTop: _fraction(j['portraitGameTop']),
      portraitPadTop: _fraction(j['portraitPadTop']),
      displayMode: DisplayMode.values.firstWhere(
          (m) => m.name == j['displayMode'],
          orElse: () => d.displayMode),
      romTreeUri: j['romTreeUri'] as String?,
      romFolderLabel: j['romFolderLabel'] as String?,
      autoShowBottom: j['autoShowBottom'] as bool? ?? d.autoShowBottom,
      // 0.3.0 had a "swap screens" switch: on meant the panel on the main
      // display.
      panelDisplayId: (j['panelDisplayId'] as num?)?.toInt() ??
          (j['swapScreens'] == true ? mainDisplay : d.panelDisplayId),
      phoneLayout: PhoneLayout.values.firstWhere(
          (m) => m.name == j['phoneLayout'],
          orElse: () => d.phoneLayout),
      fastForwardSound: FastForwardSound.values.firstWhere(
          (m) => m.name == j['fastForwardSound'],
          orElse: () => d.fastForwardSound),
      raUser: j['raUser'] as String?,
      raApiKey: j['raApiKey'] as String?,
    );
  }

  String encode() => jsonEncode(toJson());

  /// For get_storage: everything except secrets. The RetroAchievements user
  /// and key live in the Android Keystore-backed [SecretStore]; [encode] (with
  /// them) is only sent in memory to the bottom engine.
  String encodeForStorage() => jsonEncode(toJson()
    ..remove('raApiKey')
    ..remove('raUser'));

  static AppConfig decode(String? s) {
    if (s == null || s.isEmpty) return const AppConfig();
    try {
      return AppConfig.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return const AppConfig();
    }
  }
}

/// How the bottom screen window is hosted (see android/.../BottomScreen*.kt).
enum DisplayMode {
  /// Foreground service + overlay window: keeps showing while the game is
  /// in front. Needs "display over other apps".
  service,

  /// Plain `android.app.Presentation` owned by the activity. Simplest, but
  /// Android may hide it when the activity goes to the background.
  activity,
}

/// Phones with one screen: how the built-in emulator lays out a game.
enum PhoneLayout {
  /// Upright: the game on top, the game's panel and the on-screen
  /// controller below it, like a dual-screen handheld on one screen.
  portrait,

  /// Sideways: the game fills the screen, the on-screen controller on its
  /// sides, no panel.
  landscape,
}

/// Built-in emulator: the game's sound while fast-forwarding. The music
/// and effects come from the game itself, so they always speed up with it;
/// this only sets how loud they are.
enum FastForwardSound {
  /// Full volume.
  normal,

  /// Quieter (30 %).
  low,

  /// Silent until fast-forward is released.
  mute;

  /// Volume in percent, as the emulator takes it.
  int get volume => switch (this) {
        FastForwardSound.normal => 100,
        FastForwardSound.low => 30,
        FastForwardSound.mute => 0,
      };
}
