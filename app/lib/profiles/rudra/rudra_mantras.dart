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
  (RudraElement(null, 'rudra_thunder', 0xFFF5C02E), RudraElement(null, 'rudra_wind', 0xFF3DBA6A)),
  (RudraElement('SOA', 'rudra_light', 0xFFF1F0F5), RudraElement('SERE', 'rudra_dark', 0xFF6C5FD3)),
];
