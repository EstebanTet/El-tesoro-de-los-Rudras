/// Mantra roots as written in the Spanish and English versions.
///
/// IG, AQU, SOA and SERE are explained by the game's own books and
/// characters. TEO, TOU and LEF, and the endings, come from the fan guide at
/// https://fantasyanime.com/valhalla/rudra_mantra.htm; the words are in the
/// Spanish ROM's dictionary. The pairs are those of the Status screen.
class RudraElement {
  const RudraElement(this.root, this.nameKey, this.color);
  final String root;
  final String nameKey;
  final int color;
}

const rudraOpposites = [
  (RudraElement('IG', 'rudra_fire', 0xFFE5484D), RudraElement('AQU', 'rudra_water', 0xFF4C7EE8)),
  (RudraElement('TOU', 'rudra_thunder', 0xFFF5C02E), RudraElement('TEO', 'rudra_wind', 0xFF3DBA6A)),
  (RudraElement('SOA', 'rudra_light', 0xFFF1F0F5), RudraElement('SERE', 'rudra_dark', 0xFF6C5FD3)),
];

const rudraHealing = RudraElement('LEF', 'rudra_heal', 0xFFFF9EC4);

const rudraSuffixes = ['NA', 'REX', 'NATES', 'GOD'];
