/// Donkey Kong Country 3 levels, grouped by world in map order.
///
/// Level ids (the value of `parent_level` and the index into `level_flags`)
/// come from the BlueImp78 DKC3 disassembly (ca35c30, constants.asm:
/// "!level_lakeside_limbo = $0025") and agree with the Archipelago DKC3
/// world (tag 0.6.7, debe4cf, Levels.py). Both target USA v1.0.
///
/// `level_flags[id]` bits: 0x02 cleared, 0x04 / 0x08 / 0x10 bonus 1-3,
/// 0x20 DK Coin (Archipelago Rom.py "0xDC3003: [0x657, 5]" = Lakeside Limbo
/// DK Coin; disassembly bank_BB CODE_BBD51C "ORA #$0020").
/// Level and world names are the original US names (not translated).
class Dkc3Level {
  const Dkc3Level(this.name, this.id, {this.bonusCount = 2, this.boss = false});

  final String name;
  final int id;
  final int bonusCount;
  final bool boss;

  bool get hasDkCoin => !boss;
}

class Dkc3World {
  const Dkc3World(this.name, this.levels);
  final String name;
  final List<Dkc3Level> levels;
}

const dkc3Worlds = [
  Dkc3World('Lake Orangatanga', [
    Dkc3Level('Lakeside Limbo', 0x25),
    Dkc3Level('Doorstop Dash', 0x28),
    Dkc3Level('Tidal Trouble', 0x27),
    Dkc3Level("Skidda's Row", 0x2B),
    Dkc3Level('Murky Mill', 0x2A),
    Dkc3Level("Belcha's Barn", 0x1D, bonusCount: 0, boss: true),
  ]),
  Dkc3World('Kremwood Forest', [
    Dkc3Level('Barrel Shield Bust-Up', 0x30),
    Dkc3Level('Riverside Race', 0x32),
    Dkc3Level('Squeals on Wheels', 0x29),
    Dkc3Level("Springin' Spiders", 0x2F),
    Dkc3Level('Bobbing Barrel Brawl', 0x34),
    Dkc3Level("Arich's Ambush", 0x1E, bonusCount: 0, boss: true),
  ]),
  Dkc3World('Cotton-Top Cove', [
    Dkc3Level("Bazza's Blockade", 0x35),
    Dkc3Level('Rocket Barrel Ride', 0x38),
    Dkc3Level('Kreeping Klasps', 0x26),
    Dkc3Level('Tracker Barrel Trek', 0x39),
    Dkc3Level('Fish Food Frenzy', 0x36),
    Dkc3Level("Squirt's Showdown", 0x1F, bonusCount: 0, boss: true),
  ]),
  Dkc3World('Mekanos', [
    Dkc3Level('Fire-Ball Frenzy', 0x3B),
    Dkc3Level('Demolition Drain-Pipe', 0x40),
    Dkc3Level('Ripsaw Rage', 0x2E),
    Dkc3Level('Blazing Bazukas', 0x3C),
    Dkc3Level('Low-G Labyrinth', 0x3E),
    Dkc3Level('KAOS Karnage', 0x20, bonusCount: 0, boss: true),
  ]),
  Dkc3World('K3', [
    Dkc3Level('Krevice Kreepers', 0x41),
    Dkc3Level('Tearaway Toboggan', 0x2D),
    Dkc3Level('Barrel Drop Bounce', 0x3A),
    Dkc3Level('Krack-Shot Kroc', 0x3D),
    Dkc3Level('Lemguin Lunge', 0x2C),
    Dkc3Level("Bleak's House", 0x21, bonusCount: 0, boss: true),
  ]),
  Dkc3World('Razor Ridge', [
    Dkc3Level('Buzzer Barrage', 0x44),
    Dkc3Level('Kong-Fused Cliffs', 0x42),
    Dkc3Level('Floodlit Fish', 0x37),
    Dkc3Level('Pothole Panic', 0x45),
    Dkc3Level('Ropey Rumpus', 0x43),
    Dkc3Level("Barbos's Barrier", 0x22, bonusCount: 0, boss: true),
  ]),
  Dkc3World('KAOS Kore', [
    Dkc3Level('Konveyor Rope Klash', 0x48),
    Dkc3Level('Creepy Caverns', 0x46),
    Dkc3Level('Lightning Lookout', 0x33),
    Dkc3Level('Koindozer Klamber', 0x47),
    Dkc3Level('Poisonous Pipeline', 0x3F),
    Dkc3Level('Kastle KAOS', 0x23, bonusCount: 0, boss: true),
  ]),
  Dkc3World('Krematoa', [
    Dkc3Level('Stampede Sprint', 0x49, bonusCount: 3),
    Dkc3Level('Criss Kross Cliffs', 0x4A),
    Dkc3Level('Tyrant Twin Tussle', 0x4B, bonusCount: 3),
    Dkc3Level('Swoopy Salvo', 0x31, bonusCount: 3),
    Dkc3Level('Rocket Rush', 0x4C, bonusCount: 0),
    Dkc3Level('Knautilus', 0x24, bonusCount: 0, boss: true),
  ]),
];

/// Bits of the bonus rooms in `level_flags[id]`.
const dkc3BonusMasks = [0x04, 0x08, 0x10];
