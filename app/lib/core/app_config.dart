import 'dart:convert';

/// Settings shared by both Flutter engines. The top engine owns and persists
/// them; the bottom engine receives a copy (entry-point args at start, then
/// `config` messages through the native relay).
class AppConfig {
  const AppConfig({
    this.pollHz = 10,
    this.localeTag = 'en_US',
    this.followGame = true,
    this.gameLanguage,
    this.lightTheme = false,
    this.displayMode = DisplayMode.service,
    this.romTreeUri,
    this.romFolderLabel,
    this.autoShowBottom = true,
    this.panelDisplayId = autoPanelDisplay,
    this.panelSize = 100,
    this.phoneLayout = PhoneLayout.landscape,
    this.fastForwardSound = FastForwardSound.low,
    this.shaderEnabled = false,
    this.shaderId,
    this.shaderBottom = false,
    this.raUser,
    this.raApiKey,
  });

  final int pollHz;

  /// `languageCode_countryCode`, one of [AppLocales.supported].
  final String localeTag;

  /// Menus in the language the game is played in, when they are translated to it.
  final bool followGame;

  /// `es`, `en` or `ja`: the one played last; set by the Android side.
  final String? gameLanguage;

  /// The language of the menus: [localeTag] unless they follow the game.
  String get menuTag => (followGame ? gameTags[gameLanguage] : null) ?? localeTag;

  static const gameTags = {'es': 'es_ES', 'en': 'en_US', 'ja': 'ja_JP'};

  /// Light colours instead of the default dark ones (AMOLED).
  final bool lightTheme;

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

  /// How big the panel is drawn, in per cent of what fits its screen best.
  final int panelSize;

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
  static const minPanelSize = 60, maxPanelSize = 160;
  static const maxPollHz = 30;

  AppConfig copyWith({
    int? pollHz,
    String? localeTag,
    bool? followGame,
    String? gameLanguage,
    bool? lightTheme,
    bool? shaderEnabled,
    String? shaderId,
    bool clearShaderId = false,
    bool? shaderBottom,
    DisplayMode? displayMode,
    String? romTreeUri,
    String? romFolderLabel,
    bool? autoShowBottom,
    int? panelDisplayId,
    int? panelSize,
    PhoneLayout? phoneLayout,
    FastForwardSound? fastForwardSound,
  }) =>
      AppConfig(
        pollHz: pollHz ?? this.pollHz,
        localeTag: localeTag ?? this.localeTag,
        followGame: followGame ?? this.followGame,
        gameLanguage: gameLanguage ?? this.gameLanguage,
        lightTheme: lightTheme ?? this.lightTheme,
        shaderEnabled: shaderEnabled ?? this.shaderEnabled,
        shaderId: clearShaderId ? null : shaderId ?? this.shaderId,
        shaderBottom: shaderBottom ?? this.shaderBottom,
        displayMode: displayMode ?? this.displayMode,
        romTreeUri: romTreeUri ?? this.romTreeUri,
        romFolderLabel: romFolderLabel ?? this.romFolderLabel,
        autoShowBottom: autoShowBottom ?? this.autoShowBottom,
        panelDisplayId: panelDisplayId ?? this.panelDisplayId,
        panelSize: panelSize ?? this.panelSize,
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

  Map<String, dynamic> toJson() => {
        'pollHz': pollHz,
        'locale': localeTag,
        'menusFollowGame': followGame,
        'gameLanguage': gameLanguage,
        'lightTheme': lightTheme,
        'shaderEnabled': shaderEnabled,
        'shaderId': shaderId,
        'shaderBottom': shaderBottom,
        'displayMode': displayMode.name,
        'romTreeUri': romTreeUri,
        'romFolderLabel': romFolderLabel,
        'autoShowBottom': autoShowBottom,
        'panelDisplayId': panelDisplayId,
        'panelSize': panelSize,
        'oneScreen': phoneLayout.name,
        'fastForwardSound': fastForwardSound.name,
        'raUser': raUser,
        'raApiKey': raApiKey,
      };

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    const d = AppConfig();
    return AppConfig(
      pollHz: ((j['pollHz'] as num?)?.toInt() ?? d.pollHz)
          .clamp(minPollHz, maxPollHz),
      localeTag: j['locale'] as String? ?? d.localeTag,
      // Up to 1.5.2 this was 'followGame'. A language of the game fixed there kept the panel
      // in it when the game was played in another.
      followGame: j['menusFollowGame'] as bool? ??
          (gameTags.containsValue(j['locale']) ? d.followGame : j['followGame'] as bool? ?? d.followGame),
      gameLanguage: j['gameLanguage'] as String?,
      lightTheme: j['lightTheme'] as bool? ?? d.lightTheme,
      shaderEnabled: j['shaderEnabled'] as bool? ?? d.shaderEnabled,
      shaderId: j['shaderId'] as String?,
      shaderBottom: j['shaderBottom'] as bool? ?? d.shaderBottom,
      displayMode: DisplayMode.values.firstWhere(
          (m) => m.name == j['displayMode'],
          orElse: () => d.displayMode),
      romTreeUri: j['romTreeUri'] as String?,
      romFolderLabel: j['romFolderLabel'] as String?,
      autoShowBottom: j['autoShowBottom'] as bool? ?? d.autoShowBottom,
      panelSize: ((j['panelSize'] as num?)?.toInt() ?? d.panelSize).clamp(minPanelSize, maxPanelSize),
      // 0.3.0 had a "swap screens" switch: on meant the panel on the main
      // display.
      panelDisplayId: (j['panelDisplayId'] as num?)?.toInt() ??
          (j['swapScreens'] == true ? mainDisplay : d.panelDisplayId),
      // Up to 1.3.0 this was 'phoneLayout', and upright unless changed.
      phoneLayout: PhoneLayout.values.firstWhere(
          (m) => m.name == j['oneScreen'],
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
  /// Upright: the game on top and its panel below, like a dual-screen
  /// handheld on one screen.
  portrait,

  /// Sideways: the game fills the screen, and its panel takes the place of
  /// the game with a swipe along the right side.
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
