/// Donkey Kong Country (the first one) levels, grouped by world in game order.
///
/// Level ids (the value of `level_id` and the index into `stage_flags`) and
/// bonus masks come from the MultiworldGG DKC1 world, worlds/dkc/Levels.py at
/// 2f594ac ("jungle_hijinxs_clear: [0x00, 0x16]",
/// "reptile_rumble_bonus_1: [0x02, 0x01, 0x02]"), cross-checked with the
/// entrance ids of the Yoshifanatic1 disassembly (c2080f4,
/// Misc_Defines_DKC1.asm). Both target USA v1.0.
///
/// `stage_flags[id]`: bit 0 = cleared, each bonus room has its own bit.
/// Level and world names are the original US names (not translated).
class Dkc1Level {
  const Dkc1Level(this.name, this.id, {this.bonusMasks = const [], this.boss = false});

  final String name;
  final int id;

  /// Bits of `stage_flags[id]` set when each bonus room is found.
  final List<int> bonusMasks;
  final bool boss;
}

class Dkc1World {
  const Dkc1World(this.name, this.levels);
  final String name;
  final List<Dkc1Level> levels;
}

const _b2 = [0x02, 0x04];
const _b3 = [0x02, 0x04, 0x08];

const dkc1Worlds = [
  Dkc1World('Kongo Jungle', [
    Dkc1Level('Jungle Hijinxs', 0x16, bonusMasks: _b2),
    Dkc1Level('Ropey Rampage', 0x0C, bonusMasks: _b2),
    Dkc1Level('Reptile Rumble', 0x01, bonusMasks: _b3),
    Dkc1Level('Coral Capers', 0xBF),
    Dkc1Level('Barrel Cannon Canyon', 0x17, bonusMasks: _b2),
    Dkc1Level("Very Gnawty's Lair", 0xE0, boss: true),
  ]),
  Dkc1World('Monkey Mines', [
    Dkc1Level("Winky's Walkway", 0xD9, bonusMasks: [0x02]),
    Dkc1Level('Mine Cart Carnage', 0x2E),
    Dkc1Level('Bouncy Bonanza', 0x07, bonusMasks: _b2),
    Dkc1Level('Stop & Go Station', 0x31, bonusMasks: _b2),
    Dkc1Level('Millstone Mayhem', 0x42, bonusMasks: _b3),
    Dkc1Level("Necky's Nuts", 0xE1, boss: true),
  ]),
  Dkc1World('Vine Valley', [
    Dkc1Level('Vulture Culture', 0xA5, bonusMasks: _b3),
    Dkc1Level('Tree Top Town', 0xA4, bonusMasks: _b2),
    Dkc1Level('Forest Frenzy', 0xD0, bonusMasks: _b2),
    Dkc1Level('Temple Tempest', 0x43, bonusMasks: _b2),
    Dkc1Level('Orang-utan Gang', 0x0D, bonusMasks: [0x02, 0x04, 0x08, 0x10, 0x20]),
    Dkc1Level('Clam City', 0xDE),
    Dkc1Level('Bumble B Rumble', 0xE5, boss: true),
  ]),
  Dkc1World('Gorilla Glacier', [
    Dkc1Level('Snow Barrel Blast', 0x24, bonusMasks: _b3),
    Dkc1Level('Slipslide Ride', 0x6D, bonusMasks: _b3),
    Dkc1Level('Ice Age Alley', 0xA7, bonusMasks: _b2),
    Dkc1Level('Croctopus Chase', 0x3E),
    Dkc1Level('Torchlight Trouble', 0x14, bonusMasks: _b2),
    Dkc1Level('Rope Bridge Rumble', 0xCE, bonusMasks: _b2),
    Dkc1Level('Really Gnawty Rampage', 0xE2, boss: true),
  ]),
  Dkc1World('Kremkroc Industries, Inc.', [
    Dkc1Level('Oil Drum Alley', 0x40, bonusMasks: [0x02, 0x04, 0x08, 0x10]),
    Dkc1Level('Trick Track Trek', 0x2F, bonusMasks: _b3),
    Dkc1Level('Elevator Antics', 0x18, bonusMasks: _b3),
    Dkc1Level('Poison Pond', 0x22),
    Dkc1Level('Mine Cart Madness', 0x27, bonusMasks: _b3),
    Dkc1Level('Blackout Basement', 0x41, bonusMasks: _b2),
    Dkc1Level('Boss Dumb Drum', 0xE3, boss: true),
  ]),
  Dkc1World('Chimp Caverns', [
    Dkc1Level('Tanked Up Trouble', 0x30, bonusMasks: [0x02]),
    Dkc1Level('Manic Mincers', 0x12, bonusMasks: _b2),
    Dkc1Level('Misty Mine', 0x0A, bonusMasks: _b2),
    Dkc1Level('Loopy Lights', 0x36, bonusMasks: _b2),
    Dkc1Level('Platform Perils', 0x2B, bonusMasks: _b2),
    Dkc1Level("Necky's Revenge", 0xE4, boss: true),
  ]),
];

/// `level_id` as the game stores it: Reptile Rumble also shows as 0xEA
/// (MultiworldGG Client.py: "if current_level == 0xEA: current_level = 0x01").
int? dkc1NormalizeLevel(int? id) => id == 0xEA ? 0x01 : id;
