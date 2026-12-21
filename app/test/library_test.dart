import 'package:dsnes/core/memory/retroarch_protocol.dart';
import 'package:dsnes/library/cover_matcher.dart';
import 'package:dsnes/library/game_entry.dart';
import 'package:dsnes/library/library_controller.dart';
import 'package:dsnes/profiles/profile_registry.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real file names from the libretro-thumbnails repo (Named_Boxarts).
const index = [
  'Donkey Kong Country (Europe) (En,Fr,De) (Rev 1)',
  'Donkey Kong Country (Europe) (En,Fr,De)',
  'Donkey Kong Country (USA) (Rev 1)',
  'Donkey Kong Country (USA) (Rev 2)',
  'Donkey Kong Country (USA)',
  'Donkey Kong Country (USA, Europe) (Rev 2) (Virtual Console, Classic Mini, Switch Online)',
  'Donkey Kong Country - Competition Cartridge (USA)',
  "Donkey Kong Country 2 - Diddy's Kong Quest (Europe) (En,Fr) (Rev 1)",
  "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr) (Rev 1) (Virtual Console)",
  "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)",
  "Donkey Kong Country 3 - Dixie Kong's Double Trouble! (Europe) (En,Fr,De)",
  "Donkey Kong Country 3 - Dixie Kong's Double Trouble! (USA) (En,Fr)",
];

void main() {
  group('CoverMatcher', () {
    test('thumbnail file name replaces forbidden characters', () {
      expect(CoverMatcher.thumbnailFileName('A/B: C?'), 'A_B_ C_');
      expect(CoverMatcher.thumbnailFileName("Diddy's Kong Quest (USA)"),
          "Diddy's Kong Quest (USA)");
    });

    test('urls point at Named_Boxarts', () {
      final urls = CoverMatcher.urlsFor('Donkey Kong Country (USA)');
      expect(urls.first.toString(),
          'https://raw.githubusercontent.com/libretro-thumbnails/Nintendo_-_Super_Nintendo_Entertainment_System/master/Named_Boxarts/Donkey%20Kong%20Country%20(USA).png');
    });

    test('title screens and in-game pictures come from their own folders', () {
      for (final folder in [CoverMatcher.titles, CoverMatcher.snaps]) {
        final urls = CoverMatcher.urlsFor('Donkey Kong Country (USA)', folder: folder);
        expect(urls.map((u) => u.path.contains('/$folder/')), everyElement(isTrue));
      }
    });

    test('a ROM name with a subtitle finds the shorter box-art title', () {
      const index = [
        'Battletoads-Double Dragon (USA)',
        'Battletoads-Double Dragon (Europe)',
        'Battletoads in Battlemaniacs (USA)',
        'Double Dragon V - The Shadow Falls (USA)',
      ];
      expect(CoverMatcher.bestMatch('Battletoads & Double Dragon - The Ultimate Team (E)', index),
          'Battletoads-Double Dragon (Europe)');
      expect(CoverMatcher.bestMatch('Battletoads & Double Dragon - The Ultimate Team (U)', index),
          'Battletoads-Double Dragon (USA)');
      // Only a subtitle after " - ", and not a one-word title.
      expect(CoverMatcher.bestMatch('Double Dragon - Something (USA)', index), isNull);
      expect(CoverMatcher.bestMatch('Battletoads - Something (USA)', ['Battletoads (USA)']), isNull);
    });

    test('title key ignores tags, case and punctuation', () {
      expect(CoverMatcher.titleKey("Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)"),
          'donkey kong country 2 diddys kong quest');
      expect(CoverMatcher.titleKey('DONKEY KONG COUNTRY 2 - DIDDYS KONG QUEST (U) [!]'),
          'donkey kong country 2 diddys kong quest');
    });

    test('GoodTools names find the No-Intro box art', () {
      expect(CoverMatcher.bestMatch('Donkey Kong Country (U) (V1.2) [!]', index),
          'Donkey Kong Country (USA)');
      expect(CoverMatcher.bestMatch("Donkey Kong Country 2 - Diddy's Kong Quest (U) [!]", index),
          "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)");
    });

    test('region is respected', () {
      expect(CoverMatcher.bestMatch('Donkey Kong Country (E)', index),
          'Donkey Kong Country (Europe) (En,Fr,De)');
      expect(
          CoverMatcher.bestMatch("Donkey Kong Country 3 - Dixie Kong's Double Trouble! (Europe)", index),
          "Donkey Kong Country 3 - Dixie Kong's Double Trouble! (Europe) (En,Fr,De)");
    });

    test('short names fall back to a title that starts the same', () {
      expect(CoverMatcher.bestMatch('Donkey Kong Country 3 (U)', index),
          "Donkey Kong Country 3 - Dixie Kong's Double Trouble! (USA) (En,Fr)");
      // An exact title still wins over longer ones.
      expect(CoverMatcher.bestMatch('Donkey Kong Country (U)', index),
          'Donkey Kong Country (USA)');
    });

    test('no match for a different title', () {
      expect(CoverMatcher.bestMatch('Donkey Kong Country 4', index), isNull);
      expect(CoverMatcher.bestMatch('', index), isNull);
    });
  });

  group('GameEntry', () {
    test('zip uses the ROM inside as title', () {
      final g = GameEntry.fromMap({
        'name': 'dkc.zip',
        'ext': 'zip',
        'uri': 'content://x',
        'path': '/storage/emulated/0/Roms/dkc.zip',
        'size': 10,
        'innerName': 'Donkey Kong Country (USA).sfc',
      });
      expect(g.isZip, isTrue);
      expect(g.title, 'Donkey Kong Country (USA)');
      expect(g.names, ['dkc', 'Donkey Kong Country (USA)']);
    });

    test('compatibility with profiles via file names', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final registry = await ProfileRegistry.load();
      String? match(String name) => registry
          .match(CoreStatus(state: CoreState.playing, gameName: GameEntry.stripExtension(name)))
          ?.id;
      expect(match("Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr).sfc"), 'dkc2');
      expect(match('Donkey Kong Country 3 (U).smc'), 'dkc3');
      expect(match('Donkey Kong Country (U) (V1.2) [!].smc'), 'dkc1');
      expect(match('Some Other Game (USA).sfc'), isNull);
    });
  });

  test('search matches every word in any order', () {
    final g = GameEntry.fromMap({
      'name': 'Donkey Kong Country 3 (U).smc',
      'ext': 'smc',
      'uri': 'content://y',
      'size': 1,
    }).withProfile('dkc3', 'Donkey Kong Country 3');
    expect(LibraryController.matchesQuery(g, ''), isTrue);
    expect(LibraryController.matchesQuery(g, 'kong 3'), isTrue);
    expect(LibraryController.matchesQuery(g, '3   DONKEY'), isTrue);
    expect(LibraryController.matchesQuery(g, 'kong 2'), isFalse);
  });
}
