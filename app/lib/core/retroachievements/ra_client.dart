import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ra_models.dart';

/// Why a RetroAchievements call failed (values are translation keys).
enum RaError {
  unauthorized('ra_error_unauthorized'),
  network('ra_error_network'),
  server('ra_error_server');

  const RaError(this.key);
  final String key;
}

class RaException implements Exception {
  const RaException(this.error);
  final RaError error;
  @override
  String toString() => 'RaException(${error.name})';
}

/// GET returning (status code, body).
typedef RaHttpGet = Future<(int, String)> Function(Uri url);

/// Read-only RetroAchievements Web API client. The web API key (`y`) is
/// the user's own, from retroachievements.org settings; it is never logged.
///
/// It does not unlock anything: achievements are awarded by
/// the emulator, logged in to the account. This client only reads progress.
class RaClient {
  RaClient({required this.user, required this.apiKey, RaHttpGet? get})
      : _get = get ?? _httpGet;

  final String user;
  final String apiKey;
  final RaHttpGet _get;

  static const _base = '/API/';

  Future<dynamic> _call(String endpoint, Map<String, String> params) async {
    final url = Uri.https('retroachievements.org', '$_base$endpoint',
        {...params, 'y': apiKey});
    final (int status, String body) res;
    try {
      res = await _get(url);
    } catch (_) {
      throw const RaException(RaError.network);
    }
    if (res.$1 == 401 || res.$1 == 403) throw const RaException(RaError.unauthorized);
    if (res.$1 != 200) throw const RaException(RaError.server);
    try {
      return jsonDecode(res.$2);
    } catch (_) {
      throw const RaException(RaError.server);
    }
  }

  /// Checks the key and returns the user's profile.
  Future<RaProfile> profile() async {
    final j = await _call('API_GetUserProfile.php', {'u': user});
    if (j is! Map) throw const RaException(RaError.server);
    return RaProfile.fromJson(j.cast<String, dynamic>());
  }

  /// Console id of the SNES, found by name (not hard-coded: the API docs do
  /// not list the ids).
  Future<int?> snesConsoleId() async {
    final j = await _call('API_GetConsoleIDs.php', {});
    if (j is! List) return null;
    return findSnesConsoleId(j.whereType<Map>().map((m) => m.cast<String, dynamic>()));
  }

  /// Games of [consoleId] that have achievements, with their ROM hashes.
  Future<List<RaGameListEntry>> gameList(int consoleId) async {
    final j = await _call('API_GetGameList.php', {'i': '$consoleId', 'f': '1', 'h': '1'});
    if (j is! List) return const [];
    return j
        .whereType<Map>()
        .map((m) => RaGameListEntry.fromJson(m.cast<String, dynamic>()))
        .toList();
  }

  /// Box art, title screen and in-game picture of [gameId].
  Future<RaGameImages> gameImages(int gameId) async {
    final j = await _call('API_GetGame.php', {'i': '$gameId'});
    if (j is! Map) throw const RaException(RaError.server);
    return RaGameImages.fromJson(j.cast<String, dynamic>());
  }

  Future<RaGameProgress> gameProgress(int gameId) async {
    final j = await _call('API_GetGameInfoAndUserProgress.php',
        {'g': '$gameId', 'u': user, 'a': '1'});
    if (j is! Map) throw const RaException(RaError.server);
    return RaGameProgress.fromJson(j.cast<String, dynamic>());
  }

  static int? findSnesConsoleId(Iterable<Map<String, dynamic>> consoles) {
    for (final c in consoles) {
      final name = '${c['Name']}'.toLowerCase();
      if (name == 'snes' ||
          name.contains('super nintendo') ||
          name.contains('super famicom') ||
          name.startsWith('snes')) {
        final id = c['ID'];
        if (id is num) return id.toInt();
      }
    }
    return null;
  }

  /// Game whose supported hashes include [md5] (exact ROM match).
  static RaGameListEntry? matchHash(String? md5, List<RaGameListEntry> games) {
    if (md5 == null || md5.isEmpty) return null;
    final h = md5.toLowerCase();
    for (final g in games) {
      if (g.hashes.contains(h)) return g;
    }
    return null;
  }

  /// True when the game exists on the site but not this ROM: the hash of the ROM is known, none of
  /// the supported hashes is it, and the game was found by name only. An unknown hash proves nothing.
  static bool isUnsupportedVersion(String? md5, RaGameListEntry? byHash, RaGameListEntry? byName) =>
      md5 != null && md5.isNotEmpty && byHash == null && byName != null;

  /// Title without tags, case or punctuation: "Rudra no Hihou (Japan)" -> "rudra no hihou".
  static String titleKey(String name) {
    var s = name.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
    s = s.toLowerCase().replaceAll("'", '');
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    if (s.startsWith('the ')) s = s.substring(4);
    return s;
  }

  /// RetroAchievements game for a ROM name ("Donkey Kong
  /// Country 2 - Diddy's Kong Quest (USA) (En,Fr)" matches "Donkey Kong
  /// Country 2: Diddy's Kong Quest"). Hacks, homebrew and subsets ("~Hack~",
  /// "[Subset - …]") are skipped unless the ROM name asks for them.
  static RaGameListEntry? matchGame(String romName, List<RaGameListEntry> games) {
    final key = titleKey(romName);
    if (key.isEmpty) return null;
    bool special(String t) => t.startsWith('~') || t.contains('[Subset');
    final romSpecial = romName.contains('~');
    final pool = games.where((g) => special(g.title) == romSpecial).toList();
    for (final g in pool) {
      if (titleKey(g.title) == key) return g;
    }
    // "Donkey Kong Country 3 (U)" -> "Donkey Kong Country 3: Dixie Kong's …".
    final prefix = pool.where((g) => titleKey(g.title).startsWith('$key ')).toList()
      ..sort((a, b) => a.title.length.compareTo(b.title.length));
    return prefix.isEmpty ? null : prefix.first;
  }

  static Future<(int, String)> _httpGet(Uri url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'TesoroDeLosRudras';
    try {
      final req = await client.getUrl(url);
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await res.transform(utf8.decoder).join();
      return (res.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }
}
