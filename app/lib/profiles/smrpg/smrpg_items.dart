/// Item names by id, as used in the inventories ($7FF864, $7FF882,
/// $7FF8A0) and the equipment bytes of the character records.
///
/// Generated from the randomizer's item classes (`index` = id), with the
/// class names spaced out as the in-game names (USA):
/// https://github.com/Super-Mario-RPG-Randomizer/smrpg_web_randomizer/blob/5a9e2bdc61da18d75f646acd5d550d4b3e83d1db/randomizer/data/items.py
/// Ids 0-35 are weapons, 37-70 armor, 74-94 accessories, 96 and up items.
library;

const smrpgItemNames = <int, String>{
  5: 'Hammer',
  6: 'Froggie Stick',
  7: 'Nok Nok Shell',
  8: 'Punch Glove',
  9: 'Finger Shot',
  10: 'Cymbals',
  11: 'Chomp',
  12: 'Masher',
  13: 'Chomp Shell',
  14: 'Super Hammer',
  15: 'Hand Gun',
  16: 'Whomp Glove',
  17: 'Slap Glove',
  18: 'Troopa Shell',
  19: 'Parasol',
  20: 'Hurly Gloves',
  21: 'Double Punch',
  22: 'Ribbit Stick',
  23: 'Spiked Link',
  24: 'Mega Glove',
  25: 'War Fan',
  26: 'Hand Cannon',
  27: 'Sticky Glove',
  28: 'Ultra Hammer',
  29: 'Super Slap',
  30: 'Drill Claw',
  31: 'Star Gun',
  32: 'Sonic Cymbal',
  33: 'Lazy Shell',
  34: 'Frying Pan',
  35: 'Lucky Hammer',
  37: 'Shirt',
  38: 'Pants',
  39: 'Thick Shirt',
  40: 'Thick Pants',
  41: 'Mega Shirt',
  42: 'Mega Pants',
  43: 'Work Pants',
  44: 'Mega Cape',
  45: 'Happy Shirt',
  46: 'Happy Pants',
  47: 'Happy Cape',
  48: 'Happy Shell',
  49: 'Polka Dress',
  50: 'Sailor Shirt',
  51: 'Sailor Pants',
  52: 'Sailor Cape',
  53: 'Nautica Dress',
  54: 'Courage Shell',
  55: 'Fuzzy Shirt',
  56: 'Fuzzy Pants',
  57: 'Fuzzy Cape',
  58: 'Fuzzy Dress',
  59: 'Fire Shirt',
  60: 'Fire Pants',
  61: 'Fire Cape',
  62: 'Fire Shell',
  63: 'Fire Dress',
  64: 'Hero Shirt',
  65: 'Prince Pants',
  66: 'Star Cape',
  67: 'Heal Shell',
  68: 'Royal Dress',
  69: 'Super Suit',
  70: 'Lazy Shell',
  74: 'Zoom Shoes',
  75: 'Safety Badge',
  76: 'Jump Shoes',
  77: 'Safety Ring',
  78: 'Amulet',
  79: 'Scrooge Ring',
  80: 'Exp. Booster',
  81: 'Attack Scarf',
  82: 'Rare Scarf',
  83: "B'tub Ring",
  84: 'Antidote Pin',
  85: 'Wake Up Pin',
  86: 'Fearless Pin',
  87: 'Trueform Pin',
  88: 'Coin Trick',
  89: 'Ghost Medal',
  90: 'Jinx Belt',
  91: 'Feather',
  92: 'Troopa Pin',
  93: 'Signal Ring',
  94: 'Quartz Charm',
  96: 'Mushroom',
  97: 'Mid Mushroom',
  98: 'Max Mushroom',
  99: 'Honey Syrup',
  100: 'Maple Syrup',
  101: 'Royal Syrup',
  102: 'Pick Me Up',
  103: 'Able Juice',
  104: 'Bracer',
  105: 'Energizer',
  106: 'Yoshi-Ade',
  107: 'Red Essence',
  108: 'Kerokero Cola',
  109: 'Yoshi Cookie',
  110: 'Pure Water',
  111: 'Sleepy Bomb',
  112: 'Bad Mushroom',
  113: 'Fire Bomb',
  114: 'Ice Bomb',
  115: 'Flower Tab',
  116: 'Flower Jar',
  117: 'Flower Box',
  118: 'Yoshi Candy',
  119: 'Froggie Drink',
  120: 'Muku Cookie',
  121: 'Elixir',
  122: 'Megalixir',
  123: 'See Ya',
  124: 'Temple Key',
  125: 'Goodie Bag',
  126: 'Earlier Times',
  127: 'Freshen Up',
  128: 'Rare Frog Coin',
  129: 'Wallet',
  130: 'Cricket Pie',
  131: 'Rock Candy',
  132: 'Castle Key',
  134: 'Castle Key',
  135: 'Bambino Bomb',
  136: 'Sheep Attack',
  137: 'Carbo Cookie',
  138: 'Shiny Stone',
  140: 'Room Key',
  141: 'Elder Key',
  142: 'Shed Key',
  143: 'Lambs Lure',
  144: 'Fright Bomb',
  145: 'Mystery Egg',
  146: 'Beetle Box',
  147: 'Beetle Box',
  148: 'Lucky Jewel',
  150: 'Soprano Card',
  151: 'Alto Card',
  152: 'Tenor Card',
  153: 'Crystalline',
  154: 'Power Blast',
  155: 'Wilt Shroom',
  156: 'Rotten Mush',
  157: 'Moldy Mush',
  158: 'Seed',
  159: 'Fertilizer',
  161: 'Big Boo Flag',
  162: 'Dry Bones Flag',
  163: 'Greaper Flag',
  166: 'Cricket Jam',
  174: 'Bright Card',
  175: 'Mushroom',
};

/// Name of an item id, or `#id` when the table has none.
String smrpgItemName(int id) => smrpgItemNames[id] ?? '#$id';

/// Equipment slot of a piece of gear.
enum SmrpgGearSlot { weapon, armor, accessory }

/// Elements of `elementImmune` / `elementResist`, numbered as in
/// smrpgpatchbuilder's Element enum (ICE 4, THUNDER 5, FIRE 6, JUMP 7):
/// https://github.com/Super-Mario-RPG-Randomizer/smrpgpatchbuilder/blob/1802d009dd43b9d95abebbe95dc87ba113926366/src/smrpgpatchbuilder/datatypes/spells/enums.py#L74-L81
const smrpgElements = {4: 'ice', 5: 'thunder', 6: 'fire', 7: 'jump'};

/// A piece of gear: its slot, who can wear it (character indexes in
/// `smrpgCharacters`), the stats it adds, and what it protects from.
class SmrpgGear {
  const SmrpgGear(
    this.slot,
    this.wearers, {
    this.speed = 0,
    this.attack = 0,
    this.defense = 0,
    this.magAttack = 0,
    this.magDefense = 0,
    this.noKo = false,
    this.statusImmune = const [],
    this.elementImmune = const [],
    this.elementResist = const [],
  });

  final SmrpgGearSlot slot;
  final List<int> wearers;
  final int speed;
  final int attack;
  final int defense;
  final int magAttack;
  final int magDefense;

  /// Guards against mortal blows (`prevent_ko`).
  final bool noKo;

  /// Status effects it blocks, by `SmrpgStatus` index (same numbering).
  final List<int> statusImmune;

  /// Elements it blocks or halves (see [smrpgElements]).
  final List<int> elementImmune;
  final List<int> elementResist;
}

/// Every piece of gear, from the randomizer's item classes (`item_type & 3`:
/// 0 weapon, 1 armor, 2 accessory; `equip_chars`, Peach being Toadstool;
/// `speed`, `attack`, `defense`, `magic_attack`, `magic_defense`,
/// `prevent_ko`, `status_immunities`, `elemental_immunities`,
/// `elemental_resistances`):
/// https://github.com/Super-Mario-RPG-Randomizer/smrpg_web_randomizer/blob/5a9e2bdc61da18d75f646acd5d550d4b3e83d1db/randomizer/data/items.py
/// (line of each class in the comments).
const smrpgGear = <int, SmrpgGear>{
  5: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 10), // Hammer L451
  6: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 20), // FroggieStick L463
  7: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 20), // NokNokShell L475
  8: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 30), // PunchGlove L487
  9: SmrpgGear(SmrpgGearSlot.weapon, [3], attack: 12), // FingerShot L499
  10: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 30), // Cymbals L511
  11: SmrpgGear(SmrpgGearSlot.weapon, [2], attack: 10), // Chomp L523
  12: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 50), // Masher L535
  13: SmrpgGear(SmrpgGearSlot.weapon, [2], attack: 9), // ChompShell L547
  14: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 40), // SuperHammer L559
  15: SmrpgGear(SmrpgGearSlot.weapon, [3], attack: 24), // HandGun L571
  16: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 40), // WhompGlove L583
  17: SmrpgGear(SmrpgGearSlot.weapon, [1], attack: 40), // SlapGlove L595
  18: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 50), // TroopaShell L606
  19: SmrpgGear(SmrpgGearSlot.weapon, [1], attack: 50), // Parasol L618
  20: SmrpgGear(SmrpgGearSlot.weapon, [2], attack: 20), // HurlyGloves L630
  21: SmrpgGear(SmrpgGearSlot.weapon, [3], attack: 35), // DoublePunch L657
  22: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 50), // RibbitStick L669
  23: SmrpgGear(SmrpgGearSlot.weapon, [2], attack: 30), // SpikedLink L681
  24: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 60), // MegaGlove L693
  25: SmrpgGear(SmrpgGearSlot.weapon, [1], attack: 60), // WarFan L705
  26: SmrpgGear(SmrpgGearSlot.weapon, [3], attack: 45), // HandCannon L717
  27: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 60), // StickyGlove L729
  28: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 70), // UltraHammer L741
  29: SmrpgGear(SmrpgGearSlot.weapon, [1], attack: 70), // SuperSlap L753
  30: SmrpgGear(SmrpgGearSlot.weapon, [2], attack: 40), // DrillClaw L765
  31: SmrpgGear(SmrpgGearSlot.weapon, [3], attack: 57), // StarGun L777
  32: SmrpgGear(SmrpgGearSlot.weapon, [4], attack: 70), // SonicCymbal L789
  33: SmrpgGear(SmrpgGearSlot.weapon, [0], attack: 90), // LazyShellWeapon L801
  34: SmrpgGear(SmrpgGearSlot.weapon, [1], attack: 90), // FryingPan L813
  35: SmrpgGear(SmrpgGearSlot.weapon, [0]), // LuckyHammer L825
  37: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 6,
    magDefense: 6,
  ), // Shirt L835
  38: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 6,
    magDefense: 3,
  ), // Pants L848
  39: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 12,
    magDefense: 8,
  ), // ThickShirt L861
  40: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 12,
    magDefense: 6,
  ), // ThickPants L874
  41: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 18,
    magDefense: 10,
  ), // MegaShirt L887
  42: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 18,
    magDefense: 9,
  ), // MegaPants L900
  43: SmrpgGear(
    SmrpgGearSlot.armor,
    [0, 1, 2, 3, 4],
    speed: 5,
    attack: 10,
    defense: 15,
    magAttack: 10,
    magDefense: 5,
  ), // WorkPants L913
  44: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 6,
    magDefense: 3,
  ), // MegaCape L929
  45: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 24,
    magDefense: 12,
  ), // HappyShirt L942
  46: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 24,
    magDefense: 12,
  ), // HappyPants L955
  47: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 12,
    magDefense: 6,
  ), // HappyCape L968
  48: SmrpgGear(
    SmrpgGearSlot.armor,
    [2],
    defense: 6,
    magDefense: 3,
  ), // HappyShell L981
  49: SmrpgGear(
    SmrpgGearSlot.armor,
    [1],
    defense: 24,
    magDefense: 12,
  ), // PolkaDress L994
  50: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 30,
    magDefense: 15,
  ), // SailorShirt L1007
  51: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 30,
    magDefense: 15,
  ), // SailorPants L1020
  52: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 18,
    magDefense: 9,
  ), // SailorCape L1033
  53: SmrpgGear(
    SmrpgGearSlot.armor,
    [1],
    defense: 30,
    magDefense: 15,
  ), // NauticaDress L1046
  54: SmrpgGear(
    SmrpgGearSlot.armor,
    [2],
    defense: 12,
    magDefense: 6,
  ), // CourageShell L1059
  55: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 36,
    magDefense: 18,
  ), // FuzzyShirt L1072
  56: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 36,
    magDefense: 18,
  ), // FuzzyPants L1085
  57: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 24,
    magDefense: 12,
  ), // FuzzyCape L1098
  58: SmrpgGear(
    SmrpgGearSlot.armor,
    [1],
    defense: 36,
    magDefense: 18,
  ), // FuzzyDress L1111
  59: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 42,
    magDefense: 21,
  ), // FireShirt L1124
  60: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 42,
    magDefense: 21,
  ), // FirePants L1137
  61: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 30,
    magDefense: 15,
  ), // FireCape L1150
  62: SmrpgGear(
    SmrpgGearSlot.armor,
    [2],
    defense: 18,
    magDefense: 9,
  ), // FireShell L1163
  63: SmrpgGear(
    SmrpgGearSlot.armor,
    [1],
    defense: 42,
    magDefense: 21,
  ), // FireDress L1176
  64: SmrpgGear(
    SmrpgGearSlot.armor,
    [0],
    defense: 48,
    magDefense: 24,
  ), // HeroShirt L1189
  65: SmrpgGear(
    SmrpgGearSlot.armor,
    [4],
    defense: 48,
    magDefense: 24,
  ), // PrincePants L1202
  66: SmrpgGear(
    SmrpgGearSlot.armor,
    [3],
    defense: 36,
    magDefense: 18,
  ), // StarCape L1215
  67: SmrpgGear(
    SmrpgGearSlot.armor,
    [2],
    defense: 24,
    magDefense: 12,
  ), // HealShell L1228
  68: SmrpgGear(
    SmrpgGearSlot.armor,
    [1],
    defense: 48,
    magDefense: 24,
  ), // RoyalDress L1241
  69: SmrpgGear(
    SmrpgGearSlot.armor,
    [0, 1, 2, 3, 4],
    speed: 30,
    attack: 50,
    defense: 50,
    magAttack: 50,
    magDefense: 50,
    statusImmune: [0, 1, 2, 3, 4, 5, 6],
    elementImmune: [4, 5, 6, 7],
  ), // SuperSuit L1254
  70: SmrpgGear(
    SmrpgGearSlot.armor,
    [0, 1, 2, 3, 4],
    speed: -50,
    attack: -50,
    defense: 127,
    magAttack: -50,
    magDefense: 127,
    statusImmune: [0, 1, 2, 3, 4, 5, 6],
    elementImmune: [4, 5, 6, 7],
  ), // LazyShellArmor L1273
  74: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    speed: 10,
    defense: 5,
    magDefense: 5,
  ), // ZoomShoes L1292
  75: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 5,
    magDefense: 5,
    statusImmune: [0, 1, 2, 3, 4, 5, 6],
  ), // SafetyBadge L1305
  76: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0],
    speed: 2,
    defense: 1,
    magAttack: 5,
    magDefense: 1,
  ), // JumpShoes L1320
  77: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    speed: 5,
    defense: 5,
    magDefense: 5,
    noKo: true,
    statusImmune: [0, 1, 2, 3, 4, 5, 6],
    elementImmune: [4, 5, 6, 7],
  ), // SafetyRing L1335
  78: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    speed: -5,
    attack: 7,
    defense: 7,
    magAttack: 7,
    magDefense: 7,
    elementResist: [4, 5, 6, 7],
  ), // Amulet L1353
  79: SmrpgGear(SmrpgGearSlot.accessory, [0, 1, 2, 3, 4]), // ScroogeRing L1371
  80: SmrpgGear(SmrpgGearSlot.accessory, [0, 1, 2, 3, 4]), // ExpBooster L1384
  81: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0],
    speed: 30,
    attack: 30,
    defense: 30,
    magAttack: 30,
    magDefense: 30,
    noKo: true,
  ), // AttackScarf L1398
  82: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 15,
    magDefense: 15,
  ), // RareScarf L1415
  83: SmrpgGear(
    SmrpgGearSlot.accessory,
    [1],
    elementResist: [4, 5, 6, 7],
  ), // BtubRing L1428
  84: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 2,
    magDefense: 2,
    statusImmune: [2],
  ), // AntidotePin L1440
  85: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 3,
    magDefense: 3,
    statusImmune: [0, 1],
  ), // WakeUpPin L1455
  86: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 5,
    magDefense: 5,
    statusImmune: [3],
  ), // FearlessPin L1470
  87: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    defense: 4,
    magDefense: 4,
    statusImmune: [5, 6],
  ), // TrueformPin L1485
  88: SmrpgGear(SmrpgGearSlot.accessory, [0]), // CoinTrick L1500
  89: SmrpgGear(SmrpgGearSlot.accessory, [0, 1, 2, 3, 4]), // GhostMedal L1514
  90: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    speed: 12,
    attack: 27,
    defense: 27,
    noKo: true,
  ), // JinxBelt L1527
  91: SmrpgGear(
    SmrpgGearSlot.accessory,
    [0, 1, 2, 3, 4],
    speed: 20,
    defense: 5,
    magDefense: 5,
  ), // Feather L1542
  92: SmrpgGear(SmrpgGearSlot.accessory, [
    0,
    1,
    2,
    3,
    4,
  ], speed: 20), // TroopaPin L1556
  93: SmrpgGear(SmrpgGearSlot.accessory, [
    0,
    1,
    2,
    3,
    4,
  ], speed: 10), // SignalRing L1570
  94: SmrpgGear(SmrpgGearSlot.accessory, [
    0,
    1,
    2,
    3,
    4,
  ], noKo: true), // QuartzCharm L1582
};

/// Inventory groups for consumable items.
enum SmrpgItemGroup { hp, fp, fpMax, revive, attack, other }

/// What a consumable does, from its in-game description in the randomizer's
/// item classes (same file as [smrpgItemNames], lines 1596-1917):
/// "Recovers 30 HP", "Party heals 80 HP", "Recovers 10 FP", "Revives downed
/// allies", "Hit all enemies w/fire"... [amount] null = all.
class SmrpgItemEffect {
  const SmrpgItemEffect(
    this.group, {
    this.amount,
    this.party = false,
    this.fieldUse = false,
  });

  final SmrpgItemGroup group;
  final int? amount;

  /// Heals every party member instead of one chosen ally.
  final bool party;

  /// DSnes can apply it outside battle (HP and FP recovery with a known
  /// amount). Revive, attack and battle-only items are shown, not used.
  final bool fieldUse;
}

const smrpgItemEffects = <int, SmrpgItemEffect>{
  96: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 30,
    fieldUse: true,
  ), // Mushroom
  97: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 80,
    fieldUse: true,
  ), // Mid Mushroom
  98: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    fieldUse: true,
  ), // Max Mushroom: all HP
  118: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 100,
    fieldUse: true,
  ), // Yoshi Candy
  119: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 30,
    party: true,
    fieldUse: true,
  ), // Froggie Drink
  120: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 69,
    party: true,
    fieldUse: true,
  ), // Muku Cookie
  121: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 80,
    party: true,
    fieldUse: true,
  ), // Elixir
  122: SmrpgItemEffect(
    SmrpgItemGroup.hp,
    amount: 150,
    party: true,
    fieldUse: true,
  ), // Megalixir
  // "All members recover fully": whether it also refills FP is not stated.
  108: SmrpgItemEffect(SmrpgItemGroup.hp, party: true), // Kerokero Cola
  99: SmrpgItemEffect(
    SmrpgItemGroup.fp,
    amount: 10,
    fieldUse: true,
  ), // Honey Syrup
  100: SmrpgItemEffect(
    SmrpgItemGroup.fp,
    amount: 40,
    fieldUse: true,
  ), // Maple Syrup
  101: SmrpgItemEffect(
    SmrpgItemGroup.fp,
    fieldUse: true,
  ), // Royal Syrup: all FP
  // "Raise FP by 1/3/5": raises the maximum FP for good (and the current FP
  // by the same amount). To check against the game on the Thor.
  115: SmrpgItemEffect(
    SmrpgItemGroup.fpMax,
    amount: 1,
    fieldUse: true,
  ), // Flower Tab
  116: SmrpgItemEffect(
    SmrpgItemGroup.fpMax,
    amount: 3,
    fieldUse: true,
  ), // Flower Jar
  117: SmrpgItemEffect(
    SmrpgItemGroup.fpMax,
    amount: 5,
    fieldUse: true,
  ), // Flower Box
  102: SmrpgItemEffect(SmrpgItemGroup.revive), // Pick Me Up
  110: SmrpgItemEffect(SmrpgItemGroup.attack), // Pure Water
  111: SmrpgItemEffect(SmrpgItemGroup.attack), // Sleepy Bomb
  112: SmrpgItemEffect(SmrpgItemGroup.attack), // Bad Mushroom
  113: SmrpgItemEffect(SmrpgItemGroup.attack), // Fire Bomb
  114: SmrpgItemEffect(SmrpgItemGroup.attack), // Ice Bomb
  131: SmrpgItemEffect(SmrpgItemGroup.attack), // Rock Candy
  144: SmrpgItemEffect(SmrpgItemGroup.attack), // Fright Bomb
};

SmrpgItemEffect smrpgItemEffect(int id) =>
    smrpgItemEffects[id] ?? const SmrpgItemEffect(SmrpgItemGroup.other);
