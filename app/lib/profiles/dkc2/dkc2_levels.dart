/// Donkey Kong Country 2 levels, grouped by world in game order.
///
/// Level ids (the value of `level_id` and the index into the per-level flag
/// arrays) and bonus-room ids come from the Archipelago DKC2 world,
/// worlds/dkc2/Levels.py at TheLX5/Archipelago c4edc15 (US v1.1):
/// "pirate_panic_clear: [0x00, 0x03]", "pirate_panic_bonus_1: [0x03, 0x6F]"...
/// Level and world names are the original game names (not translated).
class Dkc2Level {
  const Dkc2Level(this.name, this.id, {this.bonusRooms = const [], this.boss = false, this.clearBonusId});

  final String name;

  /// Parent level id: bit in `stage_flags` (cleared) and `dk_coin_flags`.
  final int id;

  /// Bonus-room ids: bits in `bonus_flags`.
  final List<int> bonusRooms;

  /// Boss levels have no DK Coin and no bonus rooms.
  final bool boss;

  /// Stronghold Showdown records its clear as a bonus-flag bit (0xB9).
  final int? clearBonusId;

  bool get hasDkCoin => !boss && clearBonusId == null;
}

class Dkc2World {
  const Dkc2World(this.name, this.levels);
  final String name;
  final List<Dkc2Level> levels;
}

const dkc2Worlds = [
  Dkc2World('Gangplank Galleon', [
    Dkc2Level('Pirate Panic', 0x03, bonusRooms: [0x6F, 0x70]),
    Dkc2Level('Mainbrace Mayhem', 0x0C, bonusRooms: [0x78, 0x79, 0x7D]),
    Dkc2Level('Gangplank Galley', 0x04, bonusRooms: [0xA8, 0x71]),
    Dkc2Level("Lockjaw's Locker", 0x15, bonusRooms: [0x81]),
    Dkc2Level('Topsail Trouble', 0x0B, bonusRooms: [0x7B, 0x7C]),
    Dkc2Level("Krow's Nest", 0x09, boss: true),
  ]),
  Dkc2World('Crocodile Cauldron', [
    Dkc2Level('Hot-Head Hop', 0x07, bonusRooms: [0x75, 0x1C, 0x74]),
    Dkc2Level("Kannon's Klaim", 0x25, bonusRooms: [0xAB, 0xAD, 0xAA]),
    Dkc2Level('Lava Lagoon', 0x14, bonusRooms: [0x83]),
    Dkc2Level('Red-Hot Ride', 0x08, bonusRooms: [0x76, 0x77]),
    Dkc2Level("Squawks's Shaft", 0x24, bonusRooms: [0xAC, 0xBA, 0xA9]),
    Dkc2Level("Kleever's Kiln", 0x21, boss: true),
  ]),
  Dkc2World('Krem Quay', [
    Dkc2Level('Barrel Bayou', 0x28, bonusRooms: [0x89, 0x8A]),
    Dkc2Level("Glimmer's Galleon", 0x01, bonusRooms: [0x84, 0x82]),
    Dkc2Level('Krockhead Klamber', 0x29, bonusRooms: [0x8B]),
    Dkc2Level('Rattle Battle', 0x05, bonusRooms: [0x72, 0x7F, 0x73]),
    Dkc2Level('Slime Climb', 0x0A, bonusRooms: [0x7A, 0x7E]),
    Dkc2Level('Bramble Blast', 0x2D, bonusRooms: [0xA6, 0xA0]),
    Dkc2Level("Kudgel's Kontest", 0x63, boss: true),
  ]),
  Dkc2World('Krazy Kremland', [
    Dkc2Level('Hornet Hole', 0x11, bonusRooms: [0xAE, 0xB3, 0xB0]),
    Dkc2Level('Target Terror', 0x0E, bonusRooms: [0xA1, 0xC1]),
    Dkc2Level('Bramble Scramble', 0x2E, bonusRooms: [0xA2]),
    Dkc2Level('Rickety Race', 0x0F, bonusRooms: [0xC3]),
    Dkc2Level('Mudhole Marsh', 0x2C, bonusRooms: [0x8C, 0x8D]),
    Dkc2Level('Rambi Rumble', 0x02, bonusRooms: [0xB4, 0xB2]),
    Dkc2Level('King Zing Sting', 0x60, boss: true),
  ]),
  Dkc2World('Gloomy Gulch', [
    Dkc2Level('Ghostly Grove', 0x19, bonusRooms: [0x85, 0x88]),
    Dkc2Level('Haunted Hall', 0x10, bonusRooms: [0xBD, 0xC2, 0xC0]),
    Dkc2Level('Gusty Glade', 0x18, bonusRooms: [0x86, 0x87]),
    Dkc2Level('Parrot Chute Panic', 0x13, bonusRooms: [0xB1, 0xAF]),
    Dkc2Level('Web Woods', 0x17, bonusRooms: [0xA4, 0xBC]),
    Dkc2Level('Kreepy Krow', 0x0D, boss: true),
  ]),
  Dkc2World("K. Rool's Keep", [
    Dkc2Level('Arctic Abyss', 0x6C, bonusRooms: [0x93, 0x95]),
    Dkc2Level('Windy Well', 0x23, bonusRooms: [0xBB, 0xA3]),
    Dkc2Level('Castle Crush', 0x62, bonusRooms: [0xB7, 0xB8]),
    Dkc2Level("Clapper's Cavern", 0x8F, bonusRooms: [0x91, 0x92]),
    Dkc2Level('Chain Link Chamber', 0x6D, bonusRooms: [0xB5, 0xB6]),
    Dkc2Level('Toxic Tower', 0x6E, bonusRooms: [0xA5]),
    Dkc2Level('Stronghold Showdown', 0xB9, boss: true, clearBonusId: 0xB9),
  ]),
  Dkc2World('The Flying Krock', [
    Dkc2Level("Screech's Sprint", 0x2F, bonusRooms: [0xA7]),
  ]),
  Dkc2World('Lost World', [
    Dkc2Level('Jungle Jinx', 0x99),
    Dkc2Level('Black Ice Battle', 0x96),
    Dkc2Level('Klobber Karnage', 0x80),
    Dkc2Level('Fiery Furnace', 0x16),
    Dkc2Level('Animal Antics', 0x9A),
  ]),
];

/// Bit [id] of a per-level flag array published as 16 words `<array>.<i>`.
bool? dkc2Flag(Map<String, int?> values, String array, int id) {
  final word = values['$array.${(id >> 4) & 0x0F}'];
  if (word == null) return null;
  return (word >> (id & 0x0F)) & 1 == 1;
}

/// Level for a parent level id, with its world; null when not in the table.
(Dkc2World, Dkc2Level)? dkc2LevelById(int? id) {
  if (id == null) return null;
  for (final w in dkc2Worlds) {
    for (final l in w.levels) {
      if (l.id == id) return (w, l);
    }
  }
  return null;
}

/// Progress of one level from the flag arrays (null = unknown).
class Dkc2LevelProgress {
  Dkc2LevelProgress(Dkc2Level l, Map<String, int?> v)
      : cleared = l.clearBonusId != null
            ? dkc2Flag(v, 'bonus_flags', l.clearBonusId!)
            : dkc2Flag(v, 'stage_flags', l.id),
        dkCoin = l.hasDkCoin ? dkc2Flag(v, 'dk_coin_flags', l.id) : null,
        bonus = [for (final b in l.bonusRooms) dkc2Flag(v, 'bonus_flags', b)];

  final bool? cleared;
  final bool? dkCoin;
  final List<bool?> bonus;

  int get bonusDone => bonus.where((b) => b == true).length;
}
