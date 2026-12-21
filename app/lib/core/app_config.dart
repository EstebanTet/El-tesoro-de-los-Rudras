import 'dart:convert';

/// Settings shared by both Flutter engines. The top engine owns and persists
/// them; the bottom engine receives a copy (entry-point args at start, then
/// `config` messages through the native relay).
class AppConfig {
  const AppConfig({
    this.host = '127.0.0.1',
    this.port = 55355,
    this.pollHz = 10,
    this.localeTag = 'en_US',
    this.lightTheme = false,
    this.hexStart = 0x7E0000,
    this.hexLength = 256,
    this.devMode = false,
    this.showEmuStats = false,
    this.displayMode = DisplayMode.service,
    this.emulator = Emulator.dsnes,
    this.romTreeUri,
    this.romFolderPath,
    this.romFolderLabel,
    this.retroarchPackage,
    this.core = 'snes9x',
    this.corePath,
    this.downloadCovers = true,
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

  final String host;
  final int port;
  final int pollHz;

  /// `languageCode_countryCode`, one of [AppLocales.supported].
  final String localeTag;

  /// Light colours instead of the default dark ones (AMOLED).
  final bool lightTheme;

  /// DEV hex viewer range (SNES bus address).
  final int hexStart;
  final int hexLength;

  /// Bottom screen shows the DEV RAM viewer instead of the game profile.
  final bool devMode;

  /// In-app emulator shows fps, frame time, resolution and audio state in
  /// the top corner (DEV).
  final bool showEmuStats;

  /// On-screen D-pad: arrows between the directions, and wider diagonals
  /// (for motions like down, down-forward, forward in fighting games).
  final bool touchDiagonals;

  /// Phone held upright, built-in emulator: tops of the picture and of the
  /// on-screen pad as fractions of the screen height, set in Settings →
  /// Controls → Adjust position. null: the default layout.
  final double? portraitGameTop;
  final double? portraitPadTop;

  final DisplayMode displayMode;

  /// What a tap on a game opens it in.
  final Emulator emulator;

  /// ROM folder chosen with the system folder picker (persisted SAF grant).
  final String? romTreeUri;

  /// Same folder as a filesystem path, which RetroArch needs; null for
  /// providers without one (cloud folders).
  final String? romFolderPath;
  final String? romFolderLabel;

  /// RetroArch build to launch (com.retroarch / .aarch64 / .ra32); null =
  /// first one installed.
  final String? retroarchPackage;

  /// libretro core name, launched as `<dataDir>/cores/<core>_libretro_android.so`.
  final String core;

  /// Full core path, overriding [core] when RetroArch keeps cores elsewhere.
  final String? corePath;

  /// Fetch missing box art from the libretro-thumbnails project.
  final bool downloadCovers;

  /// Show the bottom screen when a game is launched from the library.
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

  /// [panelDisplayId] value that lets DSnes pick the panel's display.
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

  static const knownCores = [
    'snes9x',
    'snes9x2010',
    'bsnes',
    'bsnes_hd_beta',
    'mesen-s',
  ];

  /// Built-in emulator: run a shader preset over the picture (off by default).
  final bool shaderEnabled;

  /// Chosen preset (an id from `ShaderCatalogBridge.list`); kept while the switch is off.
  final String? shaderId;

  /// With a shader on, also shade the bottom (companion) screen's pictures.
  final bool shaderBottom;

  static const minPollHz = 1;
  static const maxPollHz = 30;
  static const maxHexLength = 1024;

  AppConfig copyWith({
    String? host,
    int? port,
    int? pollHz,
    String? localeTag,
    bool? lightTheme,
    int? hexStart,
    int? hexLength,
    bool? devMode,
    bool? showEmuStats,
    bool? touchDiagonals,
    bool? shaderEnabled,
    String? shaderId,
    bool clearShaderId = false,
    bool? shaderBottom,
    double? portraitGameTop,
    double? portraitPadTop,
    DisplayMode? displayMode,
    Emulator? emulator,
    String? romTreeUri,
    String? romFolderPath,
    String? romFolderLabel,
    String? retroarchPackage,
    String? core,
    String? corePath,
    bool? downloadCovers,
    bool? autoShowBottom,
    int? panelDisplayId,
    PhoneLayout? phoneLayout,
    FastForwardSound? fastForwardSound,
  }) =>
      AppConfig(
        host: host ?? this.host,
        port: port ?? this.port,
        pollHz: pollHz ?? this.pollHz,
        localeTag: localeTag ?? this.localeTag,
        lightTheme: lightTheme ?? this.lightTheme,
        hexStart: hexStart ?? this.hexStart,
        hexLength: hexLength ?? this.hexLength,
        devMode: devMode ?? this.devMode,
        showEmuStats: showEmuStats ?? this.showEmuStats,
        touchDiagonals: touchDiagonals ?? this.touchDiagonals,
        shaderEnabled: shaderEnabled ?? this.shaderEnabled,
        shaderId: clearShaderId ? null : shaderId ?? this.shaderId,
        shaderBottom: shaderBottom ?? this.shaderBottom,
        portraitGameTop: portraitGameTop ?? this.portraitGameTop,
        portraitPadTop: portraitPadTop ?? this.portraitPadTop,
        displayMode: displayMode ?? this.displayMode,
        emulator: emulator ?? this.emulator,
        romTreeUri: romTreeUri ?? this.romTreeUri,
        romFolderPath: romFolderPath ?? this.romFolderPath,
        romFolderLabel: romFolderLabel ?? this.romFolderLabel,
        retroarchPackage: retroarchPackage ?? this.retroarchPackage,
        core: core ?? this.core,
        corePath: corePath ?? this.corePath,
        downloadCovers: downloadCovers ?? this.downloadCovers,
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

  /// Changes the ROM folder; [path] may legitimately be null (no filesystem
  /// path), which [copyWith] cannot express.
  AppConfig withRomFolder({
    required String uri,
    required String? path,
    required String? label,
  }) =>
      AppConfig.fromJson({
        ...toJson(),
        'romTreeUri': uri,
        'romFolderPath': path,
        'romFolderLabel': label,
      });

  /// Clears the custom core path (back to [core] in the default directory).
  AppConfig withoutCorePath() => AppConfig.fromJson({...toJson(), 'corePath': null});

  /// Back to the default upright layout (picture and pad).
  AppConfig withDefaultPortraitLayout() =>
      AppConfig.fromJson({...toJson(), 'portraitGameTop': null, 'portraitPadTop': null});

  Map<String, dynamic> toJson() => {
        'host': host,
        'port': port,
        'pollHz': pollHz,
        'locale': localeTag,
        'lightTheme': lightTheme,
        'hexStart': hexStart,
        'hexLength': hexLength,
        'devMode': devMode,
        'showEmuStats': showEmuStats,
        'touchDiagonals': touchDiagonals,
        'shaderEnabled': shaderEnabled,
        'shaderId': shaderId,
        'shaderBottom': shaderBottom,
        'portraitGameTop': portraitGameTop,
        'portraitPadTop': portraitPadTop,
        'displayMode': displayMode.name,
        'emulator': emulator.name,
        'romTreeUri': romTreeUri,
        'romFolderPath': romFolderPath,
        'romFolderLabel': romFolderLabel,
        'retroarchPackage': retroarchPackage,
        'core': core,
        'corePath': corePath,
        'downloadCovers': downloadCovers,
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
      host: j['host'] as String? ?? d.host,
      port: (j['port'] as num?)?.toInt() ?? d.port,
      pollHz: ((j['pollHz'] as num?)?.toInt() ?? d.pollHz)
          .clamp(minPollHz, maxPollHz),
      localeTag: j['locale'] as String? ?? d.localeTag,
      lightTheme: j['lightTheme'] as bool? ?? d.lightTheme,
      hexStart: (j['hexStart'] as num?)?.toInt() ?? d.hexStart,
      hexLength: ((j['hexLength'] as num?)?.toInt() ?? d.hexLength)
          .clamp(16, maxHexLength),
      devMode: j['devMode'] as bool? ?? d.devMode,
      showEmuStats: j['showEmuStats'] as bool? ?? d.showEmuStats,
      touchDiagonals: j['touchDiagonals'] as bool? ?? d.touchDiagonals,
      shaderEnabled: j['shaderEnabled'] as bool? ?? d.shaderEnabled,
      shaderId: j['shaderId'] as String?,
      shaderBottom: j['shaderBottom'] as bool? ?? d.shaderBottom,
      portraitGameTop: _fraction(j['portraitGameTop']),
      portraitPadTop: _fraction(j['portraitPadTop']),
      displayMode: DisplayMode.values.firstWhere(
          (m) => m.name == j['displayMode'],
          orElse: () => d.displayMode),
      emulator: Emulator.values.firstWhere(
          (m) => m.name == j['emulator'],
          orElse: () => d.emulator),
      romTreeUri: j['romTreeUri'] as String?,
      romFolderPath: j['romFolderPath'] as String?,
      romFolderLabel: j['romFolderLabel'] as String?,
      retroarchPackage: j['retroarchPackage'] as String?,
      core: j['core'] as String? ?? d.core,
      corePath: j['corePath'] as String?,
      downloadCovers: j['downloadCovers'] as bool? ?? d.downloadCovers,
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
  /// Foreground service + overlay window: keeps showing while RetroArch is
  /// in front. Needs "display over other apps".
  service,

  /// Plain `android.app.Presentation` owned by the activity. Simplest, but
  /// Android may hide it when the activity goes to the background.
  activity,
}

/// Which emulator runs the games.
enum Emulator {
  /// DSnes' built-in bsnes core (`EmulatorActivity`).
  dsnes,

  /// RetroArch, launched with the chosen core.
  retroarch,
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
