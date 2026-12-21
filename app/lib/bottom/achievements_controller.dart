import 'dart:async';

import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../core/app_config.dart';
import '../core/memory/in_app_emu_source.dart';
import '../core/retroachievements/ra_client.dart';
import '../core/retroachievements/ra_login_channel.dart';
import '../core/retroachievements/ra_models.dart';
import '../library/rom_hash_index.dart';
import '../profiles/profile_engine.dart';
import '../settings/ra_emulator_login_controller.dart';
import 'bottom_window_focus.dart';

enum BottomTab { panel, achievements }

/// Bottom screen: RetroAchievements progress for the running game.
///
/// The game is found by ROM hash (computed by the library and looked up by
/// the name from GET_STATUS), else by name, in the SNES game list (cached 7
/// days), then progress is refreshed every minute
/// while the achievements tab is open (every 15 s when the built-in emulator
/// runs with a login, which is what awards achievements there). Progress is
/// read-only: RetroArch, logged in to the same account, awards the others.
class AchievementsController extends GetxService {
  AchievementsController(this.engine,
      {RaClient Function(AppConfig)? clientFor, RaLoginChannel? loginChannel})
      : _loginChannel = loginChannel ?? const RaLoginChannel(),
        _clientFor = clientFor ??
            ((c) => RaClient(user: c.raUser ?? '', apiKey: c.raApiKey ?? ''));

  static const storageName = 'dsnes_ra';
  static const _listTtl = Duration(days: 7);
  static const _listKey = 'snesGamesV2';
  static const _refresh = Duration(seconds: 60);
  static const _refreshAwarding = Duration(seconds: 15);

  final ProfileEngine engine;
  final RaClient Function(AppConfig) _clientFor;
  final RaLoginChannel _loginChannel;
  late final GetStorage _box = GetStorage(storageName);

  /// Sign-in form shown in the tab while the built-in emulator has no login.
  late final login = RaEmulatorLoginController(
    channel: _loginChannel,
    onUserChanged: (_) => refreshLogin(),
    windowFocus: const BottomWindowFocus(),
    fixedUser: () => engine.config.value.raUser,
  );

  final tab = BottomTab.panel.obs;
  final progress = Rxn<RaGameProgress>();
  final loading = false.obs;

  /// Translation key of the last error, or 'ra_no_game' when the running
  /// game has no achievement set.
  final error = RxnString();
  final lastUpdate = Rxn<DateTime>();

  /// The running game is on the site, but this version of the ROM is not one it supports: the list
  /// is the site's, and its achievements cannot be earned with this ROM.
  final unsupportedVersion = false.obs;

  Timer? _timer;
  String? _gameName;
  int? _gameId;
  final _workers = <Worker>[];

  bool get enabled => engine.config.value.hasRetroAchievements;

  /// The game runs in DSnes' own emulator.
  bool get inAppEmulator => engine.readMethod.value == InAppEmuSource.method;

  /// The built-in emulator holds a RetroAchievements login.
  final emulatorLoggedIn = false.obs;

  /// The built-in emulator is the one awarding achievements.
  bool get awardedByDsnes => inAppEmulator && emulatorLoggedIn.value;

  /// The tab asks for a login instead of listing achievements.
  bool get needsEmulatorLogin => inAppEmulator && !emulatorLoggedIn.value;

  Future<void> refreshLogin() async {
    final was = awardedByDsnes;
    await login.refresh();
    final st = login.status.value;
    final account = engine.config.value.raUser;
    // A login of another user name than the account's does not count.
    emulatorLoggedIn.value = st.loggedIn &&
        (account == null || st.user?.toLowerCase() == account.toLowerCase());
    if (was != awardedByDsnes) _schedule();
  }

  @override
  void onInit() {
    super.onInit();
    _workers
      ..add(ever(engine.status, (_) => _onStatus()))
      ..add(ever(engine.config, (_) => _onConfig()))
      ..add(ever(engine.readMethod, (_) => _schedule()))
      ..add(ever(tab, (_) => _onTab()));
    refreshLogin();
    _onStatus();
  }

  void _onTab() {
    if (tab.value == BottomTab.achievements) refreshLogin();
    _schedule();
  }

  String? _accountKey;

  void _onConfig() {
    final key = '${engine.config.value.raUser}|${engine.config.value.raApiKey}';
    if (key == _accountKey) return;
    _accountKey = key;
    refreshLogin();
    _gameName = null;
    _gameId = null;
    progress.value = null;
    error.value = null;
    _onStatus();
  }

  void _onStatus() {
    _accountKey ??= '${engine.config.value.raUser}|${engine.config.value.raApiKey}';
    final s = engine.status.value;
    final name = s.hasContent ? s.gameName : null;
    if (name == _gameName) return;
    _gameName = name;
    _gameId = null;
    matchedBy.value = null;
    unsupportedVersion.value = false;
    progress.value = null;
    error.value = null;
    if (name != null && enabled) refresh();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!enabled || _gameName == null || tab.value != BottomTab.achievements) return;
    if (unsupportedVersion.value) return;
    _timer = Timer.periodic(awardedByDsnes ? _refreshAwarding : _refresh, (_) => refresh());
  }

  /* The server takes a moment to show an unlock it has just received, so the list is read again
     a few times, not once. */
  static const _afterUnlock = [Duration(seconds: 1), Duration(seconds: 4), Duration(seconds: 10)];

  /// The built-in emulator reported an unlocked achievement.
  Future<void> onAchievementUnlocked() async {
    for (final wait in _afterUnlock) {
      await Future<void>.delayed(wait);
      await refresh();
    }
  }

  Future<void> refresh() async {
    final name = _gameName;
    if (!enabled || name == null || loading.value) return;
    /* Nothing of this list can be earned, and it does not change with the game: read once. */
    if (unsupportedVersion.value && progress.value != null) return;
    loading.value = true;
    try {
      final client = _clientFor(engine.config.value);
      _gameId ??= await _findGame(client, name);
      if (name != _gameName) return; // game changed meanwhile
      if (_gameId == null) {
        error.value = 'ra_no_game';
        return;
      }
      progress.value = await client.gameProgress(_gameId!);
      lastUpdate.value = DateTime.now();
      error.value = null;
      if (unsupportedVersion.value) _schedule();
    } on RaException catch (e) {
      error.value = e.error.key;
    } finally {
      loading.value = false;
    }
  }

  /// How the current game was found: 'hash' (exact ROM) or 'name'.
  final matchedBy = RxnString();

  /// By ROM hash first (from the library's hash index), then by name.
  Future<int?> _findGame(RaClient client, String romName) async {
    final games = await _snesGames(client);
    final md5 = RomHashIndex.lookup(await RomHashIndex.read(), romName);
    final byHash = RaClient.matchHash(md5, games);
    if (byHash != null) {
      matchedBy.value = 'hash';
      return byHash.id;
    }
    final byName = RaClient.matchGame(romName, games);
    matchedBy.value = byName == null ? null : 'name';
    unsupportedVersion.value = RaClient.isUnsupportedVersion(md5, byHash, byName);
    return byName?.id;
  }

  Future<List<RaGameListEntry>> _snesGames(RaClient client) async {
    // v2: includes ROM hashes.
    final saved = _box.read<Map>(_listKey);
    final at = DateTime.tryParse('${saved?['at']}');
    if (saved != null && at != null && DateTime.now().difference(at) < _listTtl) {
      return (saved['games'] as List)
          .whereType<Map>()
          .map((m) => RaGameListEntry.fromJson(m.cast<String, dynamic>()))
          .toList();
    }
    final consoleId = _box.read<int>('snesConsoleId') ?? await client.snesConsoleId();
    if (consoleId == null) throw const RaException(RaError.server);
    await _box.write('snesConsoleId', consoleId);
    final games = await client.gameList(consoleId);
    await _box.write(_listKey, {
      'at': DateTime.now().toIso8601String(),
      'games': [for (final g in games) g.toJson()],
    });
    return games;
  }

  @override
  void onClose() {
    login.dispose();
    _timer?.cancel();
    for (final w in _workers) {
      w.dispose();
    }
    super.onClose();
  }
}
