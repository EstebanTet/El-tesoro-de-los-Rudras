import 'dart:convert';

import 'package:dsnes/core/app_config.dart';
import 'package:dsnes/core/retroachievements/ra_client.dart';
import 'package:dsnes/core/retroachievements/ra_models.dart';
import 'package:dsnes/library/game_entry.dart';
import 'package:dsnes/library/rom_hash_index.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shaped like the HTTP examples in api-docs.retroachievements.org
/// (Achievements is a map keyed by id).
const progressJson = '''
{
  "ID": 228, "Title": "Donkey Kong Country 2: Diddy's Kong Quest",
  "ConsoleID": 3, "ConsoleName": "SNES/Super Famicom",
  "ImageIcon": "/Images/000001.png",
  "NumAchievements": 3, "NumAwardedToUser": 2, "NumAwardedToUserHardcore": 1,
  "UserCompletion": "66.67%",
  "Achievements": {
    "10": {"ID": 10, "Title": "First", "Description": "d1", "Points": 5,
           "BadgeName": "111", "DisplayOrder": 1,
           "DateEarned": "2026-01-01 10:00:00", "DateEarnedHardcore": "2026-01-01 10:00:00",
           "type": "progression"},
    "11": {"ID": 11, "Title": "Second", "Description": "d2", "Points": 10,
           "BadgeName": "222", "DisplayOrder": 2, "DateEarned": "2026-01-02 10:00:00"},
    "12": {"ID": 12, "Title": "Third", "Description": "d3", "Points": 25,
           "BadgeName": "333", "DisplayOrder": 3, "type": "missable"}
  }
}
''';

void main() {
  group('models', () {
    test('game progress parses the achievements map', () {
      final p = RaGameProgress.fromJson(jsonDecode(progressJson) as Map<String, dynamic>);
      expect(p.title, "Donkey Kong Country 2: Diddy's Kong Quest");
      expect(p.total, 3);
      expect(p.earned, 2);
      expect(p.earnedHardcore, 1);
      expect(p.points, 40);
      expect(p.earnedPoints, 15);
      // Still to do first, then earned, each by DisplayOrder.
      expect(p.achievements.map((a) => a.id), [12, 10, 11]);
      expect(p.achievements.first.type, 'missable');
    });

    test('badge urls (locked / unlocked) and relative images', () {
      final p = RaGameProgress.fromJson(jsonDecode(progressJson) as Map<String, dynamic>);
      expect(p.achievements.first.badgeUrl, 'https://media.retroachievements.org/Badge/333_lock.png');
      expect(p.achievements.last.badgeUrl, 'https://media.retroachievements.org/Badge/222.png');
      expect(raImageUrl('/Images/000001.png'), 'https://media.retroachievements.org/Images/000001.png');
    });

    test('a game without achievements may come back as an empty list', () {
      final p = RaGameProgress.fromJson({'ID': 1, 'Title': 'X', 'Achievements': []});
      expect(p.total, 0);
    });
  });

  group('client', () {
    test('sends u/y, parses the profile and never needs a password', () async {
      late Uri seen;
      final c = RaClient(
        user: 'player',
        apiKey: 'secret',
        get: (u) async {
          seen = u;
          return (200, '{"User":"player","TotalPoints":1234,"TotalSoftcorePoints":5,"LastGameID":228}');
        },
      );
      final p = await c.profile();
      expect(seen.path, '/API/API_GetUserProfile.php');
      expect(seen.queryParameters, {'u': 'player', 'y': 'secret'});
      expect(p.user, 'player');
      expect(p.totalPoints, 1234);
      expect(p.lastGameId, 228);
    });

    test('game images: API_GetGame paths become media URLs', () async {
      late Uri seen;
      final c = RaClient(
        user: 'player',
        apiKey: 'secret',
        get: (u) async {
          seen = u;
          return (200, '{"Title":"X","ImageBoxArt":"/Images/000001.png","ImageTitle":"/Images/000002.png","ImageIngame":""}');
        },
      );
      final img = await c.gameImages(423);
      expect(seen.path, '/API/API_GetGame.php');
      expect(seen.queryParameters['i'], '423');
      expect(img.boxArt, 'https://media.retroachievements.org/Images/000001.png');
      expect(img.title, 'https://media.retroachievements.org/Images/000002.png');
      expect(img.inGame, isEmpty);
    });

    test('401 is reported as unauthorized (checked against the live API)', () async {
      final c = RaClient(
          user: 'x',
          apiKey: 'bad',
          get: (_) async => (401, '{"message":"Unauthenticated."}'));
      expect(c.profile(),
          throwsA(isA<RaException>().having((e) => e.error, 'error', RaError.unauthorized)));
    });

    test('network failures and bad bodies', () async {
      final down = RaClient(user: 'x', apiKey: 'k', get: (_) async => throw Exception('dns'));
      expect(down.profile(),
          throwsA(isA<RaException>().having((e) => e.error, 'error', RaError.network)));
      final junk = RaClient(user: 'x', apiKey: 'k', get: (_) async => (200, '<html>'));
      expect(junk.profile(),
          throwsA(isA<RaException>().having((e) => e.error, 'error', RaError.server)));
    });

    test('progress asks for award metadata', () async {
      late Uri seen;
      final c = RaClient(
          user: 'p', apiKey: 'k', get: (u) async => (seen = u, (200, progressJson)).$2);
      await c.gameProgress(228);
      expect(seen.queryParameters, {'g': '228', 'u': 'p', 'a': '1', 'y': 'k'});
    });

    test('SNES console id is found by name, not hard-coded', () {
      expect(
          RaClient.findSnesConsoleId([
            {'ID': 1, 'Name': 'Genesis/Mega Drive'},
            {'ID': 77, 'Name': 'SNES/Super Famicom'},
          ]),
          77);
      expect(RaClient.findSnesConsoleId([{'ID': 1, 'Name': 'NES/Famicom'}]), isNull);
    });
  });

  group('game matching', () {
    const games = [
      RaGameListEntry(1, 'Donkey Kong Country', 40),
      RaGameListEntry(2, "Donkey Kong Country 2: Diddy's Kong Quest", 50),
      RaGameListEntry(3, "Donkey Kong Country 3: Dixie Kong's Double Trouble!", 60),
      RaGameListEntry(4, '~Hack~ Donkey Kong Country: Return of Gang-Plank', 20),
      RaGameListEntry(5, 'Donkey Kong Country [Subset - Bonus]', 10),
      RaGameListEntry(6, 'International Superstar Soccer Deluxe', 30),
    ];
    int? m(String rom) => RaClient.matchGame(rom, games)?.id;

    test('No-Intro and GoodTools names', () {
      expect(m("Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)"), 2);
      expect(m('Donkey Kong Country (U) (V1.2) [!]'), 1);
      expect(m('Donkey Kong Country 3 (U)'), 3);
      expect(m('International Superstar Soccer Deluxe (Europe)'), 6);
    });

    test('hacks and subsets are not picked for retail ROMs', () {
      expect(m('Donkey Kong Country (USA)'), 1);
      expect(m('Some Homebrew (PD)'), isNull);
    });
  });

  group('hash matching', () {
    test('game list hashes are parsed lower case and matched exactly', () {
      final g = RaGameListEntry.fromJson({
        'ID': 228,
        'Title': "Donkey Kong Country 2: Diddy's Kong Quest",
        'NumAchievements': 50,
        'Hashes': ['ABCDEF0123456789ABCDEF0123456789'],
      });
      final list = [const RaGameListEntry(1, 'Other', 5, ['ffff']), g];
      expect(RaClient.matchHash('abcdef0123456789abcdef0123456789', list)?.id, 228);
      expect(RaClient.matchHash('ABCDEF0123456789ABCDEF0123456789', list)?.id, 228);
      expect(RaClient.matchHash('0000', list), isNull);
      expect(RaClient.matchHash(null, list), isNull);
      // Survives the on-disk cache.
      expect(RaGameListEntry.fromJson(g.toJson()).hashes, g.hashes);
    });

    test('game list asks for hashes', () async {
      late Uri seen;
      final c = RaClient(user: 'p', apiKey: 'k', get: (u) async => (seen = u, (200, '[]')).$2);
      await c.gameList(3);
      expect(seen.queryParameters, {'i': '3', 'f': '1', 'h': '1', 'y': 'k'});
    });

    test('hash index keys cover the zip name and the ROM inside', () {
      final g = GameEntry.fromMap({
        'name': 'DKC2.zip',
        'ext': 'zip',
        'uri': 'content://a',
        'size': 1,
        'innerName': "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr).sfc",
      });
      final index = {for (final k in RomHashIndex.keysFor(g)) k: 'abc'};
      expect(RomHashIndex.lookup(index, 'DKC2'), 'abc');
      expect(RomHashIndex.lookup(index, "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)"), 'abc');
      expect(RomHashIndex.lookup(index, 'dkc2.zip'), 'abc');
      expect(RomHashIndex.lookup(index, 'Other'), isNull);
      expect(RomHashIndex.lookup(index, null), isNull);
    });
  });

  group('config', () {
    test('the user name and the API key are never written to plain storage', () {
      final c = const AppConfig().withRetroAchievements('player', 'secret-key');
      expect(c.encodeForStorage(), isNot(contains('secret-key')));
      expect(c.encodeForStorage(), isNot(contains('player')));
      expect(AppConfig.decode(c.encode()).raUser, 'player');
      // The in-memory relay to the bottom engine still carries it.
      expect(AppConfig.decode(c.encode()).raApiKey, 'secret-key');
      expect(AppConfig.decode(c.encodeForStorage()).raApiKey, isNull);
    });

    test('account round-trips and clears', () {
      final c = const AppConfig().withRetroAchievements(' player ', ' key ');
      expect(c.hasRetroAchievements, isTrue);
      final back = AppConfig.decode(c.encode());
      expect((back.raUser, back.raApiKey), ('player', 'key'));
      final cleared = back.withRetroAchievements(null, '');
      expect(cleared.hasRetroAchievements, isFalse);
      expect(cleared.raUser, isNull);
      expect(cleared.raApiKey, isNull);
    });
  });

  test('library entries carry patches and MSU-1', () {
    final g = GameEntry.fromMap({
      'name': 'dkc.zip',
      'ext': 'zip',
      'uri': 'content://z',
      'size': 1,
      'patches': ['bps'],
      'msu1': true,
    });
    expect(g.patches, ['bps']);
    expect(g.hasMods, isTrue);
    expect(g.msu1NeedsUnzip, isTrue);
  });
}
