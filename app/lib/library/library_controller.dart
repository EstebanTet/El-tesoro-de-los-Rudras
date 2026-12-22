import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../controls/controls_mapping.dart';
import '../controls/controls_service.dart';
import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/memory/memory_source.dart';
import '../core/retroachievements/ra_client.dart';
import '../core/retroachievements/ra_models.dart';
import '../core/settings_service.dart';
import '../profiles/profile_registry.dart';
import 'cover_service.dart';
import 'game_entry.dart';
import 'library_bridge.dart';
import 'rom_hash_index.dart';

/// Main screen: games in the chosen ROM folder, search, compatibility
/// badges, and launching a game in RetroArch.
class LibraryController extends GetxController {
  LibraryController({this.bridge = const LibraryBridge()});

  final LibraryBridge bridge;
  final settings = Get.find<SettingsService>();
  final display = Get.find<DisplayBridge>();
  final registry = Get.find<ProfileRegistry>();

  final searchCtrl = TextEditingController();
  final games = <GameEntry>[].obs;
  final query = ''.obs;
  final onlyCompatible = false.obs;
  final loading = false.obs;
  final error = RxnString();
  final launching = RxnString(); // uri of the game being launched

  /// DSnes was started by another app handing it a ROM: the library stays
  /// hidden behind a loading screen until the game is up.
  static bool startedWithRom = false;
  late final opening = startedWithRom.obs;

  /// Per-game core ("bsnes_hd_beta" for one game, the default for the rest),
  /// keyed by the game's content URI.
  final coreOverrides = <String, String>{}.obs;
  final _box = GetStorage();
  static const _coresKey = 'coreOverrides';

  /// Names the user gave to games (by content URI), e.g. "DKC2 (usa)(rev1)"
  /// renamed to "Donkey Kong Country 2". Covers still match the file name.
  final customNames = <String, String>{}.obs;
  static const _namesKey = 'gameNames';

  /// Name shown for [g]: the user's, else the ROM name.
  String nameOf(GameEntry g) => customNames[g.uri] ?? g.title;

  /// Empty or unchanged [name] goes back to the ROM name.
  void rename(GameEntry g, String name) {
    final n = name.trim();
    if (n.isEmpty || n == g.title) {
      customNames.remove(g.uri);
    } else {
      customNames[g.uri] = n;
    }
    _box.write(_namesKey, Map.of(customNames));
    games.refresh();
  }

  /// Redraws the grid after a cover change.
  void coverChanged() => games.refresh();

  List<RaGameListEntry>? _raGames;

  /// RetroAchievements client for the account in Settings, or null.
  RaClient? raClient() => config.hasRetroAchievements
      ? RaClient(user: config.raUser!, apiKey: config.raApiKey!)
      : null;

  /// RetroAchievements game of [g]: by ROM hash, else by name; null without
  /// an account or a match. The SNES game list is kept for the session.
  Future<int?> raGameId(GameEntry g) async {
    final client = raClient();
    if (client == null) return null;
    var games = _raGames;
    if (games == null) {
      final consoleId = await client.snesConsoleId();
      if (consoleId == null) return null;
      games = _raGames = await client.gameList(consoleId);
    }
    final hit = _box.read<Map>(_hashesKey)?[g.uri];
    var md5 = hit is Map && hit['size'] == g.size ? hit['md5'] as String? : null;
    if (md5 == null) {
      try {
        md5 = await bridge.hashRom(g);
      } catch (_) {}
    }
    final byHash = RaClient.matchHash(md5, games);
    if (byHash != null) return byHash.id;
    for (final name in g.names) {
      final byName = RaClient.matchGame(name, games);
      if (byName != null) return byName.id;
    }
    return null;
  }

  /// Core used for [g]: its own, else the default from Settings.
  String coreFor(GameEntry g) => coreOverrides[g.uri] ?? config.core;

  /// null = back to the default core.
  void setCore(GameEntry g, String? core) {
    if (core == null) {
      coreOverrides.remove(g.uri);
    } else {
      coreOverrides[g.uri] = core;
    }
    _box.write(_coresKey, Map.of(coreOverrides));
  }

  AppConfig get config => settings.config.value;
  bool get hasFolder => config.romTreeUri != null;

  /// The game inside a private build, if this is one.
  final own = Rxn<GameEntry>();

  /// There is somewhere to take games from.
  bool get hasGames => own.value != null || hasFolder;

  /// Games after search and the "compatible only" filter; compatible first,
  /// then by title.
  List<GameEntry> get visible {
    final list = games.where((g) {
      if (onlyCompatible.value && !g.isCompatible) return false;
      return matchesQuery(g, query.value, customNames[g.uri]);
    }).toList();
    list.sort((a, b) {
      if (a.isCompatible != b.isCompatible) return a.isCompatible ? -1 : 1;
      return nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
    });
    return list;
  }

  /// Every word of [query] must appear in the title, file name or profile
  /// name ("kong 3" finds "Donkey Kong Country 3").
  static bool matchesQuery(GameEntry g, String query, [String? customName]) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final hay = [customName ?? '', g.title, g.fileName, g.profileTitle ?? ''].join(' ').toLowerCase();
    return words.every(hay.contains);
  }

  int get compatibleCount => games.where((g) => g.isCompatible).length;

  @override
  void onInit() {
    super.onInit();
    searchCtrl.addListener(() => query.value = searchCtrl.text);
    final saved = _box.read<Map>(_coresKey);
    if (saved != null) coreOverrides.assignAll(saved.map((k, v) => MapEntry('$k', '$v')));
    final names = _box.read<Map>(_namesKey);
    if (names != null) customNames.assignAll(names.map((k, v) => MapEntry('$k', '$v')));
    bridge.listenOpenedRom(playOpened, onLeftGame: leftGame);
    playOpened();
    _load();
  }

  Future<void> _load() async {
    final game = await bridge.ownGame();
    if (game != null) own.value = _withProfile(game);
    if (!hasGames) return;
    await scan();
    await _start();
  }

  /// This app is for one game: once its ROM is in the folder, opening the app
  /// opens the game's title screen, unless the player has just left it.
  Future<void> _start() async {
    final place = await bridge.takeLeftFor();
    return place == null ? _openRudra() : leftGame(place);
  }

  /// True while Settings was opened from the title screen: leaving it goes back there.
  final backToGame = false.obs;

  /// The player left the game for [place]: `settings`, or the library.
  Future<void> leftGame(String place) async {
    if (place != 'settings' || backToGame.value) return;
    backToGame.value = true;
    await Get.toNamed('/settings');
    final back = backToGame.value;
    backToGame.value = false;
    if (back) await _openRudra();
  }

  /// From Settings, the list of games instead of the title screen.
  void showLibrary() {
    backToGame.value = false;
    Get.until((route) => route.isFirst);
  }

  Future<void> _openRudra() async {
    if (opening.value || launching.value != null || config.emulator != Emulator.dsnes) return;
    final rudra = games.where((g) => g.profileId == 'rudra').toList()
      ..sort((a, b) => a.fileName.compareTo(b.fileName));
    if (rudra.isEmpty) return;
    final err = await playInternal(rudra.first);
    if (err != null) _showLaunchError(err);
  }

  /// Plays the ROM another app opened with VIEW, if there is one, in the
  /// emulator chosen in Settings, as a tap on a library game does.
  Future<void> playOpened() async {
    final ({GameEntry? game, String? error}) taken;
    try {
      taken = await bridge.takeOpenedRom();
    } on PlatformException {
      return;
    }
    final opened = taken.game;
    if (opened == null) {
      opening.value = false;
      if (taken.error != null) _showLaunchError(taken.error!);
      return;
    }
    opening.value = true;
    final err = await play(_withProfile(opened));
    /* The emulator window opens right after play returns; keep the
       loading screen until it covers this one. */
    await Future<void>.delayed(const Duration(seconds: 1));
    opening.value = false;
    if (err != null) _showLaunchError(err);
  }

  void _showLaunchError(String key) =>
      Get.snackbar('launch_error_title'.tr, key.tr, snackPosition: SnackPosition.BOTTOM);

  Future<void> pickFolder() async {
    final picked = await bridge.pickFolder();
    if (picked == null) return;
    await settings.update(config.withRomFolder(
        uri: picked.uri, path: picked.path, label: picked.label));
    await scan();
  }

  /// Manual refresh: also retries covers that were not found before.
  Future<void> rescan() async {
    await Get.find<CoverService>().clearMisses();
    await scan();
  }

  Future<void> scan() async {
    final uri = config.romTreeUri;
    final mine = own.value;
    if (uri == null) {
      if (mine != null) {
        games.assignAll([mine]);
        hashLibrary();
      }
      return;
    }
    loading.value = true;
    error.value = null;
    try {
      final found = await bridge.scan(uri);
      games.assignAll([
        ?mine,
        ...found.map(_withProfile).where((g) => mine == null || g.profileId != mine.profileId),
      ]);
      hashLibrary();
    } catch (e) {
      // Permission revoked or folder gone.
      if (mine != null) games.assignAll([mine]);
      error.value = 'library_scan_failed';
    } finally {
      loading.value = false;
    }
  }

  bool _hashing = false;
  static const _hashesKey = 'romHashes';

  /// Computes the RetroAchievements hash of every ROM (cached by URI and
  /// size) and publishes name -> hash for the bottom screen, which finds
  /// the running game's achievement set by hash before falling back to the
  /// name. Only with a RetroAchievements account.
  Future<void> hashLibrary() async {
    if (_hashing || !config.hasRetroAchievements || games.isEmpty) return;
    _hashing = true;
    try {
      final cache = <String, dynamic>{...?_box.read<Map>(_hashesKey)?.cast<String, dynamic>()};
      final index = <String, String>{};
      for (final g in List.of(games)) {
        final hit = cache[g.uri];
        String? md5 = hit is Map && hit['size'] == g.size ? hit['md5'] as String? : null;
        if (md5 == null) {
          try {
            md5 = await bridge.hashRom(g);
          } catch (_) {
            md5 = null;
          }
          if (md5 != null) cache[g.uri] = {'size': g.size, 'md5': md5};
        }
        if (md5 != null) {
          for (final k in RomHashIndex.keysFor(g)) {
            index[k] = md5;
          }
        }
      }
      final live = games.map((g) => g.uri).toSet();
      cache.removeWhere((uri, _) => !live.contains(uri));
      await _box.write(_hashesKey, cache);
      await RomHashIndex.write(index);
    } finally {
      _hashing = false;
    }
  }

  /// Marks a game compatible when any of its names (zip name, ROM inside)
  /// matches a profile, the same way the bottom screen detects it from
  /// RetroArch's GET_STATUS.
  GameEntry _withProfile(GameEntry g) {
    for (final name in g.names) {
      final p = registry.match(CoreStatus(state: CoreState.playing, gameName: name));
      if (p != null) return g.withProfile(p.id, p.title);
    }
    return g;
  }

  /// Returns an error key, or null when RetroArch was started.
  Future<String?> launch(GameEntry g) async {
    if (launching.value != null) return null;
    final path = g.path;
    if (path == null) return 'launch_no_path';
    final installs = await bridge.retroArchPackages();
    if (installs.isEmpty) return 'retroarch_not_installed';
    final pkg = installs.any((i) => i.package == config.retroarchPackage)
        ? config.retroarchPackage!
        : installs.first.package;

    launching.value = g.uri;
    try {
      if (config.autoShowBottom &&
          !display.bottomShowing.value &&
          display.hasSecondaryDisplay) {
        final canShow =
            config.displayMode == DisplayMode.activity || display.canDrawOverlays.value;
        if (canShow) await display.show(config);
      }
      // A per-game core uses RetroArch's core folder; the custom core path
      // from Settings only applies to the default core.
      final own = coreOverrides[g.uri];
      return await bridge.launch(
        path: path,
        package: pkg,
        core: own ?? config.core,
        corePath: own == null ? config.corePath : null,
        uri: g.uri,
        zip: g.isZip,
      );
    } finally {
      launching.value = null;
    }
  }

  /// Opens [g] in the emulator chosen in Settings. Returns an error key, or
  /// null.
  Future<String?> play(GameEntry g) =>
      config.emulator == Emulator.dsnes ? playInternal(g) : launch(g);

  /// Translation keys sent to the emulator's native pause menu.
  static const emuMenuKeys = [
    'emu_menu_title', 'emu_menu_resume', 'emu_menu_save', 'emu_menu_load',
    'emu_menu_exit', 'emu_menu_reset', 'emu_reset_failed', 'emu_menu_slot',
    'emu_menu_empty', 'emu_menu_hint', 'emu_menu_quit', 'emu_quit_title',
    'emu_quit_message', 'emu_quit_cancel', 'emu_quit_confirm',
    'emu_state_saved', 'emu_state_save_failed', 'emu_state_loaded',
    'emu_state_load_failed', 'emu_back_again', 'emu_not_rom',
    'emu_menu_speed', 'emu_menu_cheats', 'emu_cheats_hint',
    'emu_menu_language', 'emu_language_hint',
    'emu_start_play', 'emu_start_settings', 'emu_start_heading', 'emu_start_waiting',
    'emu_music_note',
    'emu_menu_picture', 'emu_picture_hint', 'emu_picture_none', 'emu_picture_wide', 'emu_picture_pixel',
    'emu_picture_crt', 'emu_picture_smooth', 'emu_picture_lcd', 'emu_picture_own',
    'ra_warn_offline', 'ra_warn_rom', 'ra_warn_server',
  ];

  /// Plays [g] in the in-app emulator. Returns an error key, or null.
  Future<String?> playInternal(GameEntry g) async {
    if (launching.value != null) return null;
    launching.value = g.uri;
    // One screen (a phone): the layout chosen for it, and in portrait the
    // game's panel under the game.
    final single = display.displays.isNotEmpty && !display.hasSecondaryDisplay;
    final layout = single ? config.phoneLayout : null;
    try {
      return await bridge.playInternal(
        g,
        errorText: 'emu_load_failed'.tr,
        showBottom: config.autoShowBottom && display.hasSecondaryDisplay,
        phoneLayout: layout?.name,
        inlinePanel: layout == PhoneLayout.portrait &&
            config.autoShowBottom &&
            g.isCompatible,
        config: config.encode(),
        texts: {for (final k in emuMenuKeys) k: k.tr},
        showStats: config.showEmuStats,
        fastForwardVolume: config.fastForwardSound.volume,
        touchDiagonals: config.touchDiagonals,
        gameTop: config.portraitGameTop,
        padTop: config.portraitPadTop,
        shader: config.shaderEnabled ? config.shaderId : null,
        shaderBottom: config.shaderBottom,
        keys: Get.isRegistered<ControlsService>()
            ? Get.find<ControlsService>().mapping.value.androidKeyBits()
            : ControlsMapping.defaults.androidKeyBits(),
      );
    } on PlatformException {
      return 'emu_copy_failed';
    } finally {
      launching.value = null;
    }
  }

  @override
  void onClose() {
    searchCtrl.dispose();
    super.onClose();
  }
}
