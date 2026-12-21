/// Super Metroid values decoded from RAM (see assets/profiles/super_metroid.json).
/// Pure logic, no widgets, so it can be tested on its own.
library;

/// An item or beam and its bit in the collected / equipped words.
class SmItem {
  const SmItem(this.name, this.bit, {this.beam = false});

  /// In-game name, not translated.
  final String name;
  final int bit;

  /// True for the beam words ($09A6 / $09A8), false for items ($09A2 / $09A4).
  final bool beam;
}

/// Bits from PJBoy's RAM map ($09A2 / $09A6), in pause-screen order.
const smItems = <SmItem>[
  SmItem('Morph Ball', 0x0004),
  SmItem('Bombs', 0x1000),
  SmItem('Spring Ball', 0x0002),
  SmItem('Hi-Jump Boots', 0x0100),
  SmItem('Speed Booster', 0x2000),
  SmItem('Space Jump', 0x0200),
  SmItem('Screw Attack', 0x0008),
  SmItem('Varia Suit', 0x0001),
  SmItem('Gravity Suit', 0x0020),
  SmItem('Grapple Beam', 0x4000),
  SmItem('X-Ray Scope', 0x8000),
];

const smBeams = <SmItem>[
  SmItem('Charge Beam', 0x1000, beam: true),
  SmItem('Ice Beam', 0x0002, beam: true),
  SmItem('Wave Beam', 0x0001, beam: true),
  SmItem('Spazer', 0x0004, beam: true),
  SmItem('Plasma Beam', 0x0008, beam: true),
];

/// A boss: its byte in the boss bits ($7ED828 + area) and bit.
class SmBoss {
  const SmBoss(this.name, this.area, this.bit, {this.major = false});
  final String name;
  final int area;
  final int bit;
  final bool major;
}

/// From the LiveSplit autosplitter's bossFlagEnum (see the profile sources).
const smBosses = <SmBoss>[
  SmBoss('Kraid', 1, 0x1, major: true),
  SmBoss('Phantoon', 3, 0x1, major: true),
  SmBoss('Draygon', 4, 0x1, major: true),
  SmBoss('Ridley', 2, 0x1, major: true),
  SmBoss('Bomb Torizo', 0, 0x4),
  SmBoss('Spore Spawn', 1, 0x2),
  SmBoss('Crocomire', 2, 0x2),
  SmBoss('Botwoon', 4, 0x2),
  SmBoss('Golden Torizo', 2, 0x4),
  SmBoss('Mother Brain', 5, 0x2),
];

/// Area names as in the game ($079F), not translated.
const smAreas = [
  'Crateria',
  'Brinstar',
  'Norfair',
  'Wrecked Ship',
  'Maridia',
  'Tourian',
  'Ceres Station',
];

class SmState {
  SmState(this.v);

  final Map<String, int?> v;

  String? get area {
    final a = v['area'];
    return a != null && a >= 0 && a < smAreas.length ? smAreas[a] : null;
  }

  int? get areaIndex => v['area'];

  int? get energy => v['energy'];
  int? get energyMax => v['energy_max'];

  /// Energy tanks the player has (max health is 99 + 100 per tank).
  int? get tanks {
    final m = energyMax;
    return m == null ? null : ((m - 99) ~/ 100).clamp(0, 14);
  }

  /// Full tanks drawn above the two digits, as on the game's HUD.
  int? get fullTanks {
    final e = energy;
    return e == null ? null : e ~/ 100;
  }

  /// The two digits next to the tanks.
  int? get energyDigits => energy == null ? null : energy! % 100;

  /// True when the item bit is set in collected (or equipped) word.
  bool? has(SmItem i, {bool equipped = false}) {
    final key = i.beam
        ? (equipped ? 'beams_equipped' : 'beams_collected')
        : (equipped ? 'items_equipped' : 'items_collected');
    final w = v[key];
    return w == null ? null : (w & i.bit) != 0;
  }

  bool? defeated(SmBoss b) {
    final w = v['boss_bits.${b.area}'];
    return w == null ? null : (w & b.bit) != 0;
  }

  /// Items collected out of 100, from the maxima and the item/beam bits.
  /// Null while any of them is unknown.
  int? get itemCount {
    final em = v['energy_max'], rm = v['reserve_max'];
    final mm = v['missiles_max'], sm = v['supers_max'], pm = v['power_bombs_max'];
    final ic = v['items_collected'], bc = v['beams_collected'];
    if ([em, rm, mm, sm, pm, ic, bc].contains(null)) return null;
    var n = ((em! - 99) ~/ 100) + rm! ~/ 100 + mm! ~/ 5 + sm! ~/ 5 + pm! ~/ 5;
    for (final i in smItems) {
      if (ic! & i.bit != 0) n++;
    }
    for (final b in smBeams) {
      if (bc! & b.bit != 0) n++;
    }
    return n.clamp(0, 100);
  }

  /// "h:mm:ss" game time, or null.
  String? get time {
    final h = v['time_hours'], m = v['time_min'], s = v['time_sec'];
    if (h == null || m == null || s == null) return null;
    String two(int x) => x.toString().padLeft(2, '0');
    return '$h:${two(m)}:${two(s)}';
  }

  /// 0 none, 1 auto, 2 manual.
  int? get reserveMode => v['reserve_mode'];

  /// Item selected on the game's HUD: 0 none, 1 missiles, 2 super missiles,
  /// 3 power bombs, 4 grapple beam, 5 x-ray.
  int? get hudItem => v['hud_item'];
}

/// Explored map of the current area ($07F7, 64x32 tiles) and Samus' tile.
///
/// Layout from PJBoy's RAM map: two 32x32 pages of 80h bytes, 4 bytes per
/// row, most significant bit = leftmost tile, and a padding row first, so map
/// tile (x, y) is byte 80h * (x / 32) + 4 * (y + 1) + (x % 32) / 8.
class SmMap {
  SmMap(this.v);

  final Map<String, int?> v;

  static const width = 64;
  static const height = 31;

  /// Null when the byte is unknown.
  bool? explored(int x, int y) {
    if (x < 0 || x >= width || y < 0 || y >= height) return false;
    final i = 0x80 * (x >> 5) + 4 * (y + 1) + ((x & 31) >> 3);
    final b = v['map_explored.$i'];
    return b == null ? null : (b & (0x80 >> (x & 7))) != 0;
  }

  /// True once any byte of the map was read.
  bool get known => v['map_explored.4'] != null;

  /// Map tile Samus is in: the room's map position plus her position in the
  /// room (one map tile is 256 pixels).
  (int, int)? get samus {
    final rx = v['room_x'], ry = v['room_y'], sx = v['samus_x'], sy = v['samus_y'];
    if (rx == null || ry == null || sx == null || sy == null) return null;
    return (rx + (sx >> 8), ry + (sy >> 8));
  }
}
