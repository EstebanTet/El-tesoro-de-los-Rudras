/// Finds box art in the libretro-thumbnails project
/// (github.com/libretro-thumbnails/Nintendo_-_Super_Nintendo_Entertainment_System),
/// whose files are named after No-Intro ROM names. Pure logic, unit-tested.
class CoverMatcher {
  CoverMatcher._();

  static const repo =
      'libretro-thumbnails/Nintendo_-_Super_Nintendo_Entertainment_System';
  static const _system = 'Nintendo - Super Nintendo Entertainment System';

  /// libretro replaces these characters with '_' in thumbnail file names.
  static String thumbnailFileName(String romName) =>
      romName.replaceAll(RegExp(r'[&*/:`<>?\\|"]'), '_');

  /// libretro-thumbnails folders: box art, title screen, in-game picture.
  static const boxarts = 'Named_Boxarts';
  static const titles = 'Named_Titles';
  static const snaps = 'Named_Snaps';

  /// Candidate URLs for an exact name in [folder], best first.
  static List<Uri> urlsFor(String romName, {String folder = boxarts}) {
    final file = '${thumbnailFileName(romName)}.png';
    return [
      Uri.https('raw.githubusercontent.com', '/$repo/master/$folder/$file'),
      Uri.https('thumbnails.libretro.com', '/$_system/$folder/$file'),
    ];
  }

  /// Title without tags, case or punctuation:
  /// "Donkey Kong Country 2 - Diddy's Kong Quest (USA) (En,Fr)" ->
  /// "donkey kong country 2 diddys kong quest".
  static String titleKey(String name) {
    var s = name.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
    s = s.toLowerCase().replaceAll("'", '');
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    if (s.startsWith('the ')) s = s.substring(4);
    return s;
  }

  /// Region of a ROM name, from No-Intro "(USA)" or GoodTools "(U)" tags.
  static String? region(String name) {
    final tags = RegExp(r'\(([^)]*)\)')
        .allMatches(name)
        .map((m) => m[1]!.toLowerCase())
        .toList();
    for (final t in tags) {
      if (t.contains('usa') || t == 'u' || t == 'ue' || t == 'ju') return 'usa';
      if (t.contains('world')) return 'usa';
      if (t.contains('europe') || t == 'e') return 'europe';
      if (t.contains('japan') || t == 'j') return 'japan';
    }
    return null;
  }

  /// Best box-art name in [index] for [romName], or null.
  ///
  /// Same title key required; among those, prefer the ROM's own region
  /// (USA when unknown), then plain releases over revisions, Virtual
  /// Console / Switch Online re-releases, betas and prototypes.
  ///
  /// When no title is equal, a title that starts with the ROM's one is
  /// accepted ("Donkey Kong Country 3 (U)" -> "Donkey Kong Country 3 -
  /// Dixie Kong's Double Trouble! (USA) (En,Fr)"). Failing that, a ROM
  /// name with a subtitle after " - " matches by the part before it
  /// ("Battletoads & Double Dragon - The Ultimate Team (E)" ->
  /// "Battletoads-Double Dragon (Europe)").
  static String? bestMatch(String romName, Iterable<String> index) {
    final key = titleKey(romName);
    if (key.isEmpty) return null;
    final list = index.toList();
    final exact = list.where((c) => titleKey(c) == key).toList();
    if (exact.isNotEmpty) return _best(romName, exact);
    final longer = list.where((c) => titleKey(c).startsWith('$key ')).toList();
    if (longer.isNotEmpty) return _best(romName, longer);
    final dash = romName.indexOf(' - ');
    if (dash <= 0) return null;
    final main = titleKey(romName.substring(0, dash));
    if (!main.contains(' ')) return null;
    final shorter = list.where((c) => titleKey(c) == main).toList();
    return shorter.isEmpty ? null : _best(romName, shorter);
  }

  static String? _best(String romName, List<String> pool) {
    final want = region(romName) ?? 'usa';
    String? best;
    var bestScore = -1 << 30;
    for (final candidate in pool) {
      final lower = candidate.toLowerCase();
      var score = 0;
      final r = region(candidate);
      if (r == want) score += 100;
      if (r == 'usa') score += 10;
      if (r == 'europe') score += 5;
      for (final bad in ['virtual console', 'switch online', 'classic mini']) {
        if (lower.contains(bad)) score -= 30;
      }
      for (final bad in ['beta', 'proto', 'demo', 'sample']) {
        if (lower.contains(bad)) score -= 60;
      }
      if (lower.contains('(rev')) score -= 5;
      score -= candidate.length ~/ 10; // fewer extra tags
      if (score > bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    return best;
  }
}
