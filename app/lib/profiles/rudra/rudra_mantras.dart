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

/// Name (a key) and colour of a tone; null for none.
(String, int)? rudraTone(int tone) => _tones[tone];
