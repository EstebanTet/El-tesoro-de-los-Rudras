/// Enemy names and battle rewards by monster id (byte +1 of each enemy
/// slot, $7EFC01 + 80h * n).
///
/// Generated from the randomizer's enemy classes (`index` = id, `xp`,
/// `coins`, `normal_item`, `rare_item`), class names spaced out:
/// https://github.com/Super-Mario-RPG-Randomizer/smrpg_web_randomizer/blob/5a9e2bdc61da18d75f646acd5d550d4b3e83d1db/randomizer/data/enemies.py
/// (line of each class in the comments). Checked on the Thor: id 6 is a
/// Goomba (16 HP), id 1 a Spikey (20 HP).
library;

/// Name, EXP and coins won, and the items an enemy can drop (item ids).
typedef SmrpgEnemyInfo = ({
  String name,
  int exp,
  int coins,
  int? item,
  int? rareItem,
});

const smrpgEnemies = <int, SmrpgEnemyInfo>{
  0: (name: 'Terrapin', exp: 0, coins: 0, item: null, rareItem: null), // L450
  1: (name: 'Spikey', exp: 1, coins: 2, item: 99, rareItem: null), // L469
  2: (name: 'Skytroopa', exp: 1, coins: 1, item: null, rareItem: 96), // L494
  3: (
    name: 'Mad Mallet',
    exp: 20,
    coins: 1,
    item: null,
    rareItem: null,
  ), // L522
  4: (name: 'Shaman', exp: 17, coins: 4, item: 101, rareItem: 100), // L558
  5: (name: 'Crook', exp: 10, coins: 10, item: null, rareItem: 99), // L583
  6: (name: 'Goomba', exp: 1, coins: 0, item: null, rareItem: null), // L608
  7: (
    name: 'Piranha Plant',
    exp: 5,
    coins: 5,
    item: 100,
    rareItem: null,
  ), // L631
  8: (name: 'Amanita', exp: 3, coins: 0, item: null, rareItem: 96), // L657
  9: (name: 'Goby', exp: 3, coins: 2, item: 96, rareItem: null), // L684
  10: (name: 'Bloober', exp: 12, coins: 0, item: 98, rareItem: 99), // L713
  11: (
    name: 'Bandana Red',
    exp: 18,
    coins: 10,
    item: null,
    rareItem: 96,
  ), // L740
  12: (name: 'Lakitu', exp: 10, coins: 3, item: 100, rareItem: 97), // L765
  13: (name: 'Birdy', exp: 16, coins: 3, item: 105, rareItem: null), // L793
  14: (name: 'Pinwheel', exp: 23, coins: 0, item: null, rareItem: 102), // L823
  15: (name: 'Ratfunk', exp: 2, coins: 6, item: 103, rareItem: null), // L849
  16: (name: 'K9', exp: 2, coins: 0, item: null, rareItem: null), // L873
  17: (name: 'Magmite', exp: 5, coins: 1, item: null, rareItem: null), // L894
  18: (name: 'The Big Boo', exp: 2, coins: 0, item: 99, rareItem: 110), // L919
  19: (name: 'Dry Bones', exp: 12, coins: 5, item: 98, rareItem: 110), // L944
  20: (name: 'Greaper', exp: 13, coins: 0, item: 99, rareItem: 110), // L969
  21: (name: 'Sparky', exp: 4, coins: 1, item: null, rareItem: null), // L997
  22: (name: 'Chomp', exp: 10, coins: 0, item: 96, rareItem: null), // L1023
  23: (
    name: 'Pandorite',
    exp: 20,
    coins: 30,
    item: 116,
    rareItem: 116,
  ), // L1047
  24: (
    name: 'Shy Ranger',
    exp: 60,
    coins: 1,
    item: null,
    rareItem: null,
  ), // L1094
  25: (name: 'Bobomb', exp: 4, coins: 0, item: 102, rareItem: null), // L1119
  26: (name: 'Spookum', exp: 8, coins: 4, item: 97, rareItem: null), // L1154
  27: (
    name: 'Hammer Bro',
    exp: 3,
    coins: 10,
    item: 116,
    rareItem: 116,
  ), // L1179
  28: (name: 'Buzzer', exp: 4, coins: 1, item: null, rareItem: null), // L1229
  29: (name: 'Ameboid', exp: 10, coins: 0, item: 101, rareItem: null), // L1256
  30: (name: 'Gecko', exp: 10, coins: 0, item: null, rareItem: null), // L1282
  31: (name: 'Wiggler', exp: 6, coins: 10, item: null, rareItem: 99), // L1307
  32: (name: 'Crusty', exp: 25, coins: 7, item: 101, rareItem: 99), // L1332
  33: (
    name: 'Magikoopa',
    exp: 30,
    coins: 10,
    item: null,
    rareItem: null,
  ), // L1359
  34: (name: 'Leuko', exp: 20, coins: 3, item: 99, rareItem: 97), // L1409
  35: (name: 'Jawful', exp: 27, coins: 0, item: null, rareItem: 111), // L1437
  36: (name: 'Enigma', exp: 10, coins: 5, item: 100, rareItem: null), // L1461
  37: (name: 'Blaster', exp: 12, coins: 0, item: null, rareItem: 102), // L1488
  38: (name: 'Guerrilla', exp: 8, coins: 8, item: null, rareItem: 103), // L1510
  39: (name: 'Babayaga', exp: 0, coins: 0, item: null, rareItem: null), // L1536
  40: (name: 'Hobgoblin', exp: 4, coins: 3, item: 110, rareItem: 110), // L1552
  41: (name: 'Reacher', exp: 30, coins: 8, item: 101, rareItem: 102), // L1578
  42: (name: 'Shogun', exp: 24, coins: 10, item: null, rareItem: 102), // L1603
  43: (name: 'Orbuser', exp: 5, coins: 2, item: null, rareItem: 99), // L1629
  44: (
    name: 'Heavy Troopa',
    exp: 32,
    coins: 4,
    item: 153,
    rareItem: null,
  ), // L1654
  45: (name: 'Shadow', exp: 3, coins: 2, item: 102, rareItem: null), // L1682
  46: (name: 'Cluster', exp: 8, coins: 8, item: null, rareItem: 102), // L1708
  47: (name: 'Bahamutt', exp: 0, coins: 0, item: null, rareItem: null), // L1734
  48: (name: 'Octolot', exp: 6, coins: 4, item: 99, rareItem: 99), // L1769
  49: (name: 'Frogog', exp: 3, coins: 4, item: null, rareItem: 96), // L1796
  50: (name: 'Clerk', exp: 50, coins: 20, item: null, rareItem: null), // L1820
  51: (
    name: 'Gunyolk',
    exp: 100,
    coins: 10,
    item: null,
    rareItem: null,
  ), // L1870
  52: (name: 'Boomer', exp: 55, coins: 9, item: null, rareItem: null), // L1924
  53: (name: 'Remocon', exp: 8, coins: 7, item: 99, rareItem: null), // L1999
  54: (name: 'Snapdragon', exp: 4, coins: 3, item: null, rareItem: 96), // L2025
  55: (name: 'Stumpet', exp: 70, coins: 15, item: 113, rareItem: 144), // L2050
  56: (name: 'Dodo', exp: 40, coins: 0, item: null, rareItem: null), // L2078
  57: (name: 'Jester', exp: 10, coins: 10, item: null, rareItem: null), // L2132
  58: (
    name: 'Artichoker',
    exp: 12,
    coins: 10,
    item: null,
    rareItem: 144,
  ), // L2158
  59: (name: 'Arachne', exp: 6, coins: 6, item: 103, rareItem: null), // L2186
  60: (
    name: 'Carriboscis',
    exp: 10,
    coins: 4,
    item: null,
    rareItem: 103,
  ), // L2210
  61: (name: 'Hippopo', exp: 80, coins: 50, item: 131, rareItem: null), // L2236
  62: (name: 'Mastadoom', exp: 20, coins: 0, item: null, rareItem: 97), // L2264
  63: (
    name: 'Corkpedite',
    exp: 50,
    coins: 10,
    item: null,
    rareItem: 144,
  ), // L2289
  64: (
    name: 'Terracotta',
    exp: 25,
    coins: 0,
    item: null,
    rareItem: 96,
  ), // L2316
  65: (
    name: 'Spikester',
    exp: 6,
    coins: 2,
    item: null,
    rareItem: null,
  ), // L2339
  66: (name: 'Malakoopa', exp: 23, coins: 3, item: null, rareItem: 99), // L2364
  67: (name: 'Pounder', exp: 24, coins: 2, item: null, rareItem: null), // L2392
  68: (
    name: 'Poundette',
    exp: 28,
    coins: 3,
    item: null,
    rareItem: null,
  ), // L2428
  69: (name: 'Sackit', exp: 20, coins: 30, item: 101, rareItem: 98), // L2464
  70: (name: 'Gu Goomba', exp: 15, coins: 1, item: null, rareItem: 98), // L2489
  71: (name: 'Chewy', exp: 14, coins: 0, item: 111, rareItem: null), // L2514
  72: (name: 'Fireball', exp: 8, coins: 0, item: 102, rareItem: null), // L2541
  73: (name: 'Mr Kipper', exp: 8, coins: 2, item: 103, rareItem: null), // L2568
  74: (
    name: 'Factory Chief',
    exp: 80,
    coins: 90,
    item: null,
    rareItem: null,
  ), // L2597
  75: (
    name: 'Bandana Blue',
    exp: 20,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L2630
  76: (
    name: 'Manager',
    exp: 60,
    coins: 40,
    item: null,
    rareItem: null,
  ), // L2663
  77: (name: 'Bluebird', exp: 14, coins: 6, item: 104, rareItem: null), // L2717
  79: (name: 'Alley Rat', exp: 9, coins: 3, item: null, rareItem: 96), // L2747
  80: (name: 'Chow', exp: 15, coins: 3, item: null, rareItem: null), // L2771
  81: (name: 'Magmus', exp: 18, coins: 3, item: null, rareItem: 104), // L2794
  82: (name: 'Lil Boo', exp: 28, coins: 0, item: null, rareItem: null), // L2822
  83: (name: 'Vomer', exp: 19, coins: 0, item: null, rareItem: 110), // L2846
  84: (
    name: 'Glum Reaper',
    exp: 35,
    coins: 3,
    item: 110,
    rareItem: null,
  ), // L2870
  85: (
    name: 'Pyrosphere',
    exp: 17,
    coins: 2,
    item: null,
    rareItem: null,
  ), // L2897
  86: (
    name: 'Chomp Chomp',
    exp: 12,
    coins: 5,
    item: 153,
    rareItem: null,
  ), // L2924
  87: (name: 'Hidon', exp: 50, coins: 100, item: null, rareItem: null), // L2949
  88: (name: 'Sling Shy', exp: 3, coins: 20, item: null, rareItem: 99), // L2999
  89: (name: 'Robomb', exp: 6, coins: 1, item: 102, rareItem: null), // L3022
  90: (name: 'Shy Guy', exp: 2, coins: 1, item: null, rareItem: null), // L3047
  91: (name: 'Ninja', exp: 32, coins: 6, item: 100, rareItem: null), // L3070
  92: (name: 'Stinger', exp: 13, coins: 1, item: null, rareItem: 103), // L3098
  93: (
    name: 'Goombette',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L3125
  94: (name: 'Geckit', exp: 18, coins: 0, item: null, rareItem: 103), // L3159
  95: (name: 'Jabit', exp: 18, coins: 0, item: 102, rareItem: null), // L3185
  96: (
    name: 'Starcruster',
    exp: 36,
    coins: 30,
    item: 153,
    rareItem: null,
  ), // L3208
  97: (name: 'Merlin', exp: 50, coins: 20, item: null, rareItem: null), // L3235
  98: (name: 'Muckle', exp: 6, coins: 3, item: 114, rareItem: null), // L3259
  99: (name: 'Forkies', exp: 32, coins: 7, item: null, rareItem: 111), // L3288
  100: (name: 'Gorgon', exp: 20, coins: 0, item: null, rareItem: 97), // L3312
  101: (
    name: 'Big Bertha',
    exp: 35,
    coins: 7,
    item: null,
    rareItem: null,
  ), // L3338
  102: (
    name: 'Chained Kong',
    exp: 35,
    coins: 8,
    item: null,
    rareItem: 98,
  ), // L3359
  103: (name: 'Fautso', exp: 0, coins: 0, item: null, rareItem: null), // L3387
  104: (
    name: 'Strawhead',
    exp: 17,
    coins: 12,
    item: 110,
    rareItem: 110,
  ), // L3423
  105: (name: 'Juju', exp: 0, coins: 0, item: null, rareItem: null), // L3449
  106: (
    name: 'Armored Ant',
    exp: 30,
    coins: 5,
    item: 154,
    rareItem: null,
  ), // L3465
  107: (name: 'Orbison', exp: 18, coins: 0, item: 110, rareItem: null), // L3491
  108: (
    name: 'Tubo Troopa',
    exp: 40,
    coins: 11,
    item: 131,
    rareItem: null,
  ), // L3516
  109: (name: 'Doppel', exp: 40, coins: 12, item: null, rareItem: 110), // L3543
  110: (name: 'Pulsar', exp: 15, coins: 12, item: null, rareItem: 102), // L3569
  112: (
    name: 'Octovader',
    exp: 30,
    coins: 8,
    item: 154,
    rareItem: null,
  ), // L3597
  113: (name: 'Ribbite', exp: 22, coins: 8, item: 121, rareItem: null), // L3625
  114: (
    name: 'Director',
    exp: 70,
    coins: 80,
    item: null,
    rareItem: null,
  ), // L3651
  117: (name: 'Puppox', exp: 30, coins: 10, item: null, rareItem: 127), // L3702
  118: (
    name: 'Fink Flower',
    exp: 20,
    coins: 2,
    item: null,
    rareItem: 97,
  ), // L3728
  119: (name: 'Lumbler', exp: 0, coins: 0, item: null, rareItem: null), // L3755
  120: (
    name: 'Springer',
    exp: 29,
    coins: 2,
    item: null,
    rareItem: 105,
  ), // L3772
  121: (
    name: 'Harlequin',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L3797
  122: (name: 'Kriffid', exp: 35, coins: 6, item: 112, rareItem: null), // L3813
  123: (
    name: 'Spinthra',
    exp: 30,
    coins: 4,
    item: null,
    rareItem: 104,
  ), // L3841
  124: (name: 'Radish', exp: 0, coins: 0, item: null, rareItem: null), // L3867
  125: (name: 'Crippo', exp: 0, coins: 0, item: null, rareItem: null), // L3883
  126: (
    name: 'Masta Blasta',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L3899
  127: (
    name: 'Piledriver',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L3915
  128: (
    name: 'Apprentice',
    exp: 1,
    coins: 4,
    item: 97,
    rareItem: null,
  ), // L3931
  134: (
    name: 'Box Boy',
    exp: 100,
    coins: 150,
    item: null,
    rareItem: null,
  ), // L3956
  135: (name: 'Shelly', exp: 0, coins: 0, item: null, rareItem: null), // L4005
  136: (
    name: 'Superspike',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4034
  137: (
    name: 'Dodo Solo',
    exp: 70,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4050
  138: (
    name: 'Oerlikon',
    exp: 22,
    coins: 0,
    item: null,
    rareItem: 105,
  ), // L4100
  139: (
    name: 'Chester',
    exp: 150,
    coins: 200,
    item: null,
    rareItem: null,
  ), // L4126
  140: (
    name: 'Corkpedite Body',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4153
  142: (name: 'Torte', exp: 0, coins: 0, item: null, rareItem: null), // L4177
  143: (name: 'Shyaway', exp: 1, coins: 30, item: null, rareItem: 99), // L4212
  144: (
    name: 'Jinx Clone',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4238
  145: (
    name: 'Machine Made Shyster',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4271
  146: (
    name: 'Machine Made Drill Bit',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4293
  147: (
    name: 'Formless',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4314
  148: (name: 'Mokura', exp: 90, coins: 0, item: 108, rareItem: 101), // L4336
  149: (
    name: 'Fire Crystal',
    exp: 40,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4365
  150: (
    name: 'Water Crystal',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4401
  151: (
    name: 'Earth Crystal',
    exp: 50,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4437
  152: (
    name: 'Wind Crystal',
    exp: 10,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4473
  153: (
    name: 'Mario Clone',
    exp: 10,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4509
  154: (
    name: 'Peach Clone',
    exp: 1,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4545
  155: (
    name: 'Bowser Clone',
    exp: 100,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4579
  156: (
    name: 'Geno Clone',
    exp: 40,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4615
  157: (
    name: 'Mallow Clone',
    exp: 60,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4652
  158: (name: 'Shyster', exp: 3, coins: 2, item: 99, rareItem: null), // L4688
  159: (
    name: 'Kinklink',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4713
  161: (
    name: 'Hangin Shy',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L4730
  162: (name: 'Smelter', exp: 0, coins: 0, item: null, rareItem: null), // L4747
  163: (
    name: 'Machine Made Mack',
    exp: 120,
    coins: 30,
    item: null,
    rareItem: 113,
  ), // L4768
  164: (
    name: 'Machine Made Bowyer',
    exp: 150,
    coins: 40,
    item: null,
    rareItem: 114,
  ), // L4795
  165: (
    name: 'Machine Made Yaridovich',
    exp: 180,
    coins: 50,
    item: null,
    rareItem: 131,
  ), // L4821
  166: (
    name: 'Machine Made Axem Pink',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: 100,
  ), // L4847
  167: (
    name: 'Machine Made Axem Black',
    exp: 20,
    coins: 0,
    item: null,
    rareItem: 98,
  ), // L4875
  168: (
    name: 'Machine Made Axem Red',
    exp: 50,
    coins: 0,
    item: null,
    rareItem: 101,
  ), // L4901
  169: (
    name: 'Machine Made Axem Yellow',
    exp: 25,
    coins: 0,
    item: null,
    rareItem: 98,
  ), // L4928
  170: (
    name: 'Machine Made Axem Green',
    exp: 10,
    coins: 0,
    item: null,
    rareItem: 101,
  ), // L4954
  176: (
    name: 'Starslap',
    exp: 2,
    coins: 2,
    item: null,
    rareItem: null,
  ), // L4980
  177: (name: 'Mukumuku', exp: 8, coins: 1, item: null, rareItem: 100), // L5006
  178: (name: 'Zeostar', exp: 10, coins: 3, item: null, rareItem: 96), // L5033
  179: (name: 'Jagger', exp: 50, coins: 0, item: null, rareItem: null), // L5059
  180: (
    name: 'Chompweed',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5105
  181: (
    name: 'Smithy 2 Tank Head',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5123
  182: (
    name: 'Smithy 2 Safe Head',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5147
  184: (
    name: 'Microbomb',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5170
  186: (name: 'Grit', exp: 0, coins: 0, item: null, rareItem: null), // L5204
  187: (
    name: 'Neosquid',
    exp: 40,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5220
  188: (
    name: 'Yaridovich Mirage',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5253
  189: (name: 'Helio', exp: 0, coins: 0, item: null, rareItem: null), // L5285
  190: (
    name: 'Right Eye',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5315
  191: (
    name: 'Left Eye',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5407
  192: (
    name: 'Knife Guy',
    exp: 40,
    coins: 15,
    item: null,
    rareItem: null,
  ), // L5501
  193: (
    name: 'Grate Guy',
    exp: 50,
    coins: 10,
    item: 116,
    rareItem: 116,
  ), // L5559
  194: (name: 'Bundt', exp: 25, coins: 0, item: null, rareItem: null), // L5597
  195: (name: 'Jinx 1', exp: 75, coins: 0, item: null, rareItem: null), // L5663
  196: (
    name: 'Jinx 2',
    exp: 100,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5710
  197: (
    name: 'Count Down',
    exp: 140,
    coins: 100,
    item: null,
    rareItem: null,
  ), // L5756
  198: (
    name: 'Ding ALing',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5807
  199: (
    name: 'Belome 1',
    exp: 30,
    coins: 40,
    item: null,
    rareItem: null,
  ), // L5840
  200: (
    name: 'Belome 2',
    exp: 80,
    coins: 20,
    item: null,
    rareItem: null,
  ), // L5896
  202: (name: 'Smilax', exp: 0, coins: 0, item: null, rareItem: null), // L5945
  203: (name: 'Thrax', exp: 0, coins: 0, item: null, rareItem: null), // L5978
  204: (
    name: 'Megasmilax',
    exp: 120,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L5996
  205: (
    name: 'Birdetta',
    exp: 60,
    coins: 30,
    item: null,
    rareItem: null,
  ), // L6048
  206: (name: 'Eggbert', exp: 0, coins: 0, item: null, rareItem: null), // L6100
  207: (
    name: 'Axem Yellow',
    exp: 30,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6129
  208: (
    name: 'Punchinello',
    exp: 70,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6166
  209: (
    name: 'Tentacles Right',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6214
  210: (
    name: 'Axem Red',
    exp: 40,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6246
  211: (
    name: 'Axem Green',
    exp: 20,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6284
  212: (
    name: 'King Bomb',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6321
  213: (
    name: 'Mezzo Bomb',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6376
  215: (
    name: 'Raspberry',
    exp: 50,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6409
  216: (
    name: 'King Calamari',
    exp: 100,
    coins: 100,
    item: null,
    rareItem: null,
  ), // L6459
  217: (
    name: 'Tentacles Left',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6509
  218: (
    name: 'Jinx 3',
    exp: 150,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6542
  219: (
    name: 'Zombone',
    exp: 50,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6590
  220: (
    name: 'Czar Dragon',
    exp: 100,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6628
  221: (
    name: 'Cloaker',
    exp: 60,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6686
  222: (name: 'Domino', exp: 60, coins: 0, item: null, rareItem: null), // L6739
  223: (
    name: 'Mad Adder',
    exp: 200,
    coins: 0,
    item: 153,
    rareItem: 153,
  ), // L6772
  224: (name: 'Mack', exp: 24, coins: 20, item: null, rareItem: null), // L6807
  225: (
    name: 'Bodyguard',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6857
  226: (
    name: 'Yaridovich',
    exp: 120,
    coins: 50,
    item: null,
    rareItem: null,
  ), // L6891
  227: (
    name: 'Drill Bit',
    exp: 11,
    coins: 1,
    item: null,
    rareItem: null,
  ), // L6937
  228: (
    name: 'Axem Pink',
    exp: 10,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6960
  229: (
    name: 'Axem Black',
    exp: 40,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L6999
  230: (name: 'Bowyer', exp: 60, coins: 50, item: 117, rareItem: 117), // L7036
  231: (name: 'Aero', exp: 0, coins: 0, item: null, rareItem: null), // L7085
  233: (name: 'Exor', exp: 100, coins: 0, item: null, rareItem: null), // L7101
  234: (
    name: 'Smithy 1',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7177
  235: (name: 'Shyper', exp: 0, coins: 0, item: null, rareItem: null), // L7200
  236: (
    name: 'Smithy 2 Body',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7224
  237: (
    name: 'Smithy 2 Head',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7247
  238: (
    name: 'Smithy 2 Mage Head',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7270
  239: (
    name: 'Smithy 2 Chest Head',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7294
  240: (name: 'Croco 1', exp: 16, coins: 10, item: 115, rareItem: 115), // L7319
  241: (
    name: 'Croco 2',
    exp: 30,
    coins: 50,
    item: null,
    rareItem: 117,
  ), // L7368
  243: (
    name: 'Earthlink',
    exp: 200,
    coins: 0,
    item: 154,
    rareItem: 154,
  ), // L7418
  244: (name: 'Bowser', exp: 0, coins: 0, item: null, rareItem: null), // L7453
  245: (
    name: 'Axem Rangers',
    exp: 50,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7474
  246: (
    name: 'Booster',
    exp: 60,
    coins: 100,
    item: null,
    rareItem: 117,
  ), // L7530
  247: (
    name: 'Booster 2',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7584
  248: (name: 'Snifit', exp: 2, coins: 15, item: null, rareItem: 96), // L7601
  249: (
    name: 'Johnny',
    exp: 90,
    coins: 50,
    item: null,
    rareItem: null,
  ), // L7637
  250: (
    name: 'Johnny Solo',
    exp: 0,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7683
  251: (
    name: 'Valentina',
    exp: 120,
    coins: 200,
    item: null,
    rareItem: null,
  ), // L7718
  252: (
    name: 'Cloaker 2',
    exp: 60,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7773
  253: (
    name: 'Domino 2',
    exp: 60,
    coins: 0,
    item: null,
    rareItem: null,
  ), // L7806
  254: (name: 'Candle', exp: 0, coins: 0, item: null, rareItem: null), // L7838
  // Not a randomizer class; from smrpgpatchbuilder's enemy disassembly
  // (CULEXEnemy, monster id 255, 600 XP, 0 coins):
  // https://github.com/Super-Mario-RPG-Randomizer/smrpgpatchbuilder/blob/1802d009dd43b9d95abebbe95dc87ba113926366/src/disassembler_output%20copy%202/enemies/enemies.py#L7984-L8000
  255: (name: 'Culex', exp: 600, coins: 0, item: null, rareItem: null),
};
