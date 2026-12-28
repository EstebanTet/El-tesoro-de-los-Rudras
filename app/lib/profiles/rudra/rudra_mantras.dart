/// What the game itself teaches about mantras, so the panel spoils nothing.
///
/// IG, AQU, SOA and SERE are explained by its books and characters, as written
/// in the Spanish and English versions. The pairs are those of the Status
/// screen. The other roots are for the player to find out: until then they are not shown.
class RudraElement {
  const RudraElement(this.root, this.nameKey, this.color, {this.hidden = false});
  final String root;

  /// Whether the player has to find out the root.
  final bool hidden;
  final String nameKey;
  final int color;
}

const rudraOpposites = [
  (RudraElement('IG', 'rudra_fire', 0xFFE5484D), RudraElement('AQU', 'rudra_water', 0xFF4C7EE8)),
  (RudraElement('TOU', 'rudra_thunder', 0xFFF5C02E, hidden: true), RudraElement('TEO', 'rudra_wind', 0xFF2FB9B0, hidden: true)),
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
  'IG': 1, 'AQU': 2, 'TOU': 4, 'TEO': 8, 'SOA': 16, 'SERE': 32, 'LEF': 64, 'NIHI': 1024, 'PRA': 128,
};

/// What the pieces add to a mantra, as measured in the game with the seven roots of the elements and LEF: strength over the root alone,
/// and whether it goes to everyone; first with those that harm, then with LEF. Those that do not always do the same
/// are not here.
typedef RudraAdds = (int, bool, int, bool);

const rudraPrefixes = <String, RudraAdds>{
  'BILA': (48, false, 48, false),
  'BRA': (-10, false, -20, false),
  'CONT': (6, false, 6, false),
  'DEKUU': (18, false, 18, false),
  'FULL': (22, false, 22, false),
  'GINA': (25, false, 25, false),
  'GOH': (8, false, 8, false),
  'GON': (8, true, 8, false),
  'HAH': (13, false, 13, false),
  'HET': (8, false, 8, false),
  'HOR': (22, false, 22, false),
  'KI': (38, false, 38, false),
  'KIVU': (50, false, 50, false),
  'KUU': (6, false, 6, false),
  'KUUVU': (18, false, 18, false),
  'LUC': (28, false, 28, false),
  'MARLUC': (73, false, 73, false),
  'MAYOU': (16, true, 16, false),
  'MIM': (8, false, 8, false),
  'MOR': (14, false, 14, false),
  'NI': (8, false, 8, false),
  'QUAL': (-10, false, -20, false),
  'RA': (4, false, 4, false),
  'RAH': (19, false, 9, false),
  'SUU': (32, false, 32, false),
  'VU': (12, false, 12, false),
  'WA': (4, false, 4, false),
  'WAR': (16, false, 16, false),
  'WARHET': (24, false, 24, false),
  'WHI': (8, false, 8, false),
  'YOU': (8, false, 8, false),
  'YOULUC': (36, false, 36, false),
};

const rudraSuffixes = <String, RudraAdds>{
  'HEMELMA': (30, true, 8, true),
  'LUSGON': (43, true, 28, true),
  'LUSLUS': (21, false, 28, false),
  'LUSMA': (12, true, 28, true),
  'LUSNA': (12, true, 28, true),
  'LUSTOME': (27, false, 28, false),
  'MAGON': (46, true, 8, true),
  'MAMA': (6, true, 8, true),
  'MANA': (16, false, 8, false),
  'NAMA': (7, true, 28, true),
  'TOMEGON': (49, true, 48, true),
  'TOMELUS': (27, false, 48, false),
  'TOMEMA': (18, true, 48, true),
  'TOMENA': (18, true, 48, true),
  'BOLIS': (34, false, 8, false),
  'GON': (38, true, 8, true),
  'HEMEL': (32, true, 8, true),
  'LUS': (10, false, 20, false),
  'MA': (7, true, 8, true),
  'MEL': (10, true, 60, true),
  'MIM': (8, false, 8, false),
  'NA': (0, true, 20, true),
  'NAMEL': (28, true, 28, true),
  'NATE': (18, true, 28, true),
  'NATES': (45, true, 8, true),
  'RA': (7, true, 8, true),
  'RANDE': (25, true, 100, true),
  'REEM': (14, false, 8, false),
  'REX': (45, false, 8, false),
  'TE': (18, false, 8, false),
  'TEUM': (100, false, 100, false),
  'TIO': (70, false, 8, false),
  'TOME': (25, false, 40, false),
};

/// Those that always make it stronger, but not as much with every root.
const rudraUneven = ({'ES'}, {'ELLA', 'RUS', 'TOW'});

/// Those that do one thing or another by what they go with.
const rudraFickle = ({'CORBO', 'ERR', 'EX', 'IN', 'JANI', 'MOEN', 'MOONL', 'PEA', 'PIKUGAZE', 'PULM', 'RAY', 'TERAG', 'TERASORG', 'WE'}, {'AKE', 'AM', 'CATA', 'HT', 'HTO', 'IA', 'IS', 'KER', 'ME', 'NI', 'SONMO', 'TAHNA', 'TEIE', 'UNATES', 'XTO'});

/// Those that make something else of any that harms, and what (rudra_effect_N).
const rudraTurns = {'KO': 4, 'IRI': 2, 'REEM': 3};

/// Those the game always uses with the same ending: which, and what both add to the root.
const rudraPairs = {'GRAN': ('NA', 100), 'LAR': ('MEL', 70)};

/// The prefixes and suffixes to choose from: those that do the same with every root, or nearly.
/// Not two in a row, which are chosen as what they are.
final rudraRealPrefixes = {...rudraPrefixes.keys, ...rudraUneven.$1, 'KO', ...rudraPairs.keys}.difference(const {'KIVU', 'KUUVU', 'WARHET', 'YOULUC'});
final rudraRealSuffixes = {...rudraAffixes.keys, ...rudraSuffixes.keys, ...rudraUneven.$2, 'IRI'}.where((s) => !_double.hasMatch(s)).toSet();
final _double = RegExp(r'^(HEMEL|LUS|MA|NA|TOME)(GON|LUS|MA|MEL|NA|TOME)$');

/// The pieces of mantras the player has seen: those named in the dialogues, and those in the mantras written.
/// Only real ones: what is left of a made-up word is not a piece.
class RudraParts {
  RudraParts(Iterable<String> heard, Iterable<String> own) {
    [...heard, ...own].forEach(_add);
  }

  final Set<String> _prefixes = {}, _roots = {}, _suffixes = {};

  List<String> get prefixes => [...rudraRealPrefixes.where(_prefixes.contains)];
  List<String> get roots => [...rudraRoots.keys.where(_roots.contains)];
  List<String> get suffixes => [...rudraRealSuffixes.where(_suffixes.contains)];

  void _add(String word) {
    if (rudraRealSuffixes.contains(word)) _suffixes.add(word);
    if (rudraRealPrefixes.contains(word)) _prefixes.add(word);
    // Those of the chests, with a letter worn away: "KO?TOW".
    if (word.split('?') case [final before, final after]) {
      if (rudraRealPrefixes.contains(before)) _prefixes.add(before);
      if (rudraRealSuffixes.contains(after)) _suffixes.add(after);
      return;
    }
    // The root nearest the start with only prefixes before it; what follows, as far as it is known.
    for (var at = 0; at < word.length; at++) {
      final before = _split(word.substring(0, at), rudraRealPrefixes);
      if (before.join().length != at) continue;
      for (final root in rudraRoots.keys) {
        if (!word.startsWith(root, at)) continue;
        _prefixes.addAll(before);
        _roots.add(root);
        _suffixes.addAll(_split(word.substring(at + root.length), rudraRealSuffixes));
        return;
      }
    }
  }

  /// The pieces that make up [text] from its start, up to where it is something else; the longest that fit.
  static List<String> _split(String text, Set<String> pieces) {
    var best = const <String>[];
    for (final s in pieces) {
      if (!text.startsWith(s)) continue;
      final all = [s, ..._split(text.substring(s.length), pieces)];
      final more = all.join().length - best.join().length;
      if (more > 0 || more == 0 && all.length < best.length) best = all;
    }
    return best;
  }
}
