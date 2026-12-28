/// What the game itself teaches about mantras, so the panel spoils nothing.
///
/// IG, AQU, SOA and SERE are explained by its books and characters, as written
/// in the Spanish and English versions. The pairs are those of the Status
/// screen. A null root is one the player has to find out.
class RudraElement {
  const RudraElement(this.root, this.nameKey, this.color);
  final String? root;
  final String nameKey;
  final int color;
}

const rudraOpposites = [
  (RudraElement('IG', 'rudra_fire', 0xFFE5484D), RudraElement('AQU', 'rudra_water', 0xFF4C7EE8)),
  (RudraElement(null, 'rudra_thunder', 0xFFF5C02E), RudraElement(null, 'rudra_wind', 0xFF2FB9B0)),
  (RudraElement('SOA', 'rudra_light', 0xFFF1F0F5), RudraElement('SERE', 'rudra_dark', 0xFF6C5FD3)),
];

/// What is added to a mantra to change it, and what it does (a key). From the numbers of the game: with
/// IG, power 10 against one; IGLUS 20, IGTOME 35, IGREX 55, IGTIO 80; and against all, IGNA 10, IGMEL 20,
/// IGRANDE 35, IGNATES 55. Those that cure go the same way up to TOME and RANDE, not further.
/// The last two, as the game tells them.
const rudraAffixes = {
  'LUS': 'rudra_affix_lus',
  'TOME': 'rudra_affix_tome',
  'REX': 'rudra_affix_rex',
  'TIO': 'rudra_affix_tio',
  'NA': 'rudra_affix_na',
  'MEL': 'rudra_affix_mel',
  'RANDE': 'rudra_affix_rande',
  'NATES': 'rudra_affix_nates',
  'GON': 'rudra_affix_gon',
  'MIM': 'rudra_affix_mim',
};

/// What a mantra or a thing is about (Tone, in rudra_battle.cpp): those alike share a colour,
/// everywhere in the panel. The first six are the elements, in the order of [rudraOpposites].
const _tones = {
  1: ('rudra_fire', 0xFFE5484D),
  2: ('rudra_water', 0xFF4C7EE8),
  4: ('rudra_thunder', 0xFFF5C02E),
  8: ('rudra_wind', 0xFF2FB9B0),
  16: ('rudra_light', 0xFFF1F0F5),
  32: ('rudra_dark', 0xFF6C5FD3),
  64: ('rudra_cure', 0xFF3FB950),
  128: ('rudra_earth', 0xFF9A6B3F),
  256: ('rudra_help', 0xFFF08A3C),
  512: ('rudra_harm', 0xFFD657A8),
  1024: ('rudra_void', 0xFF8C93A6),
};

/// Those the opposites do not show.
const rudraOtherTones = [64, 256, 512, 128, 1024];

/// The tones in the order the lists have them: those that help first, then the elements by their opposites.
const rudraToneOrder = [64, 256, 512, 1, 2, 4, 8, 16, 32, 128, 1024];

/// Name (a key) and colour of a tone; null for none.
(String, int)? rudraTone(int tone) => _tones[tone];

/// What mantras are made on: the elements, and the others that take the same things added.
const rudraRoots = {
  'IG': 1, 'AQU': 2, 'TOU': 4, 'TEO': 8, 'SOA': 16, 'SERE': 32, 'LEF': 64, 'NIHI': 1024, 'PRA': 128, 'RAT': 0, 'LEB': 0, 'MEN': 0,
};

/// The pieces of mantras the player has seen: those named in the dialogues, and those in the mantras written.
class RudraParts {
  RudraParts(Iterable<String> heard, Iterable<String> own) {
    for (final word in heard) {
      _add(word, own: false);
    }
    for (final word in own) {
      _add(word, own: true);
    }
  }

  final Set<String> _prefixes = {}, _roots = {}, _suffixes = {};

  List<String> get prefixes => _sorted(_prefixes, rudraAffixes.keys);
  List<String> get roots => _sorted(_roots, rudraRoots.keys);
  List<String> get suffixes => _sorted(_suffixes, rudraAffixes.keys);

  static List<String> _sorted(Set<String> some, Iterable<String> first) => [
        ...first.where(some.contains),
        ...some.where((s) => !first.contains(s)).toList()..sort(),
      ];

  void _add(String word, {required bool own}) {
    if (word.contains('?')) {  // a letter worn away: what is before and after it
      final sides = word.split('?');
      if (sides.length == 2) _around(sides[0], '', sides[1]);
      return;
    }
    if (rudraAffixes.containsKey(word)) {
      _suffixes.add(word);
      // These go before as well.
      if (word == 'GON' || word == 'MIM') _prefixes.add(word);
      return;
    }
    (int, String)? found;
    for (final root in rudraRoots.keys) {
      final at = word.indexOf(root);
      // One letter alone is nothing.
      if (at < 0 || at == 1 || word.length - at - root.length == 1) continue;
      if (rudraRoots[root] == 0 && at > 0) continue;
      if (found == null || at < found.$1) found = (at, root);
    }
    if (found case (final at, final root)?) {
      _around(word.substring(0, at), root, word.substring(at + root.length));
    } else if (own) {
      _roots.add(word);
    }
  }

  void _around(String before, String root, String after) {
    for (final s in [before, root, after]) {
      if (rudraRoots.containsKey(s)) _roots.add(s);
    }
    if (before.length > 1 && !rudraRoots.containsKey(before)) _prefixes.add(before);
    if (after.length < 2 || rudraRoots.containsKey(after)) return;
    _suffixes.add(after);
    // Two in a row: LUSMA is LUS and MA.
    for (final s in rudraAffixes.keys) {
      if (!after.startsWith(s) || after.length < s.length + 2) continue;
      _suffixes
        ..add(s)
        ..add(after.substring(s.length));
    }
  }
}
