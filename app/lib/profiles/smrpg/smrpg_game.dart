/// SMRPG values decoded from RAM
/// (see assets/profiles/smrpg.json). Pure logic, no widgets, so it
/// can be tested on its own.
library;

import 'smrpg_enemies.dart';
import 'smrpg_items.dart';

/// Characters in the order of their records at $7FF800 + 14h x i.
/// In-game names (USA), not translated.
const smrpgCharacters = ['Mario', 'Toadstool', 'Bowser', 'Geno', 'Mallow'];

/// One character's field record.
class SmrpgCharacter {
  const SmrpgCharacter({
    required this.index,
    this.level,
    this.hp,
    this.hpMax,
    this.exp,
    this.speed,
    this.attack,
    this.defense,
    this.magAttack,
    this.magDefense,
    this.weapon,
    this.armor,
    this.accessory,
  });

  final int index;
  final int? level;
  final int? hp;
  final int? hpMax;
  final int? exp;
  final int? speed;
  final int? attack;
  final int? defense;
  final int? magAttack;
  final int? magDefense;

  /// Equipped item names; null when the slot is empty or not read.
  final String? weapon;
  final String? armor;
  final String? accessory;

  String get name => smrpgCharacters[index];
}

/// Battle status effects, by bit of `party_status` (bit order from
/// smrpgpatchbuilder's Status enum, see the profile).
enum SmrpgStatus {
  mute,
  sleep,
  poison,
  fear,
  berserk,
  mushroom,
  scarecrow,
  invincible,
}

/// The status effects set in [bits].
List<SmrpgStatus> smrpgStatuses(int? bits) => [
  for (final s in SmrpgStatus.values)
    if (bits != null && bits & (1 << s.index) != 0) s,
];

/// A fighter in battle (party member or enemy): its slot and HP.
class SmrpgFighter {
  const SmrpgFighter({
    required this.slot,
    required this.hp,
    required this.hpMax,
    this.character,
    this.defeated = false,
    this.enemyId,
    this.attack,
    this.defense,
    this.status = const [],
  });

  final int slot;
  final int hp;
  final int hpMax;

  /// Index in [smrpgCharacters] for party members, when known.
  final int? character;
  final bool defeated;

  /// Monster id of an enemy (see [smrpgEnemies]), its live attack and
  /// defense.
  final int? enemyId;
  final int? attack;
  final int? defense;

  /// Status effects of a party member (see [smrpgStatuses]).
  final List<SmrpgStatus> status;

  SmrpgEnemyInfo? get enemy => enemyId == null ? null : smrpgEnemies[enemyId];

  /// The same fighter showing [hp] instead (held-back HP in battle).
  SmrpgFighter withHp(int hp) => SmrpgFighter(
    slot: slot,
    hp: hp,
    hpMax: hpMax,
    character: character,
    defeated: defeated && hp == 0,
    enemyId: enemyId,
    attack: attack,
    defense: defense,
    status: status,
  );

  double get fraction => hpMax <= 0 ? 0 : (hp / hpMax).clamp(0, 1).toDouble();
}

class SmrpgState {
  SmrpgState(this.v);

  final Map<String, int?> v;

  int? _a(String id, int i) => v['$id.$i'];

  bool get inBattle => v['battle'] == 1;

  int? get coins => v['coins'];
  int? get frogCoins => v['frog_coins'];
  int? get fp => v['fp'];
  int? get fpMax => v['fp_max'];

  /// FP in battle ($7EFA0C, measured on the Thor, see the profile): the
  /// battle keeps its own count and writes it to [fp] when it ends. Null
  /// when not in battle or above the max FP, which battles do not change.
  int? get battleFp {
    final b = v['battle_fp'];
    final max = fpMax;
    if (!inBattle || b == null || max == null || b > max) return null;
    return b;
  }

  SmrpgCharacter character(int i) => SmrpgCharacter(
    index: i,
    level: _a('char_level', i),
    hp: _a('char_hp', i),
    hpMax: _a('char_hp_max', i),
    exp: _a('char_exp', i),
    speed: _a('char_speed', i),
    attack: _a('char_attack', i),
    defense: _a('char_defense', i),
    magAttack: _a('char_mag_attack', i),
    magDefense: _a('char_mag_defense', i),
    weapon: _item(_a('char_weapon', i)),
    armor: _item(_a('char_armor', i)),
    accessory: _item(_a('char_accessory', i)),
  );

  static String? _item(int? id) =>
      id == null || id == 0xFF ? null : smrpgItemName(id);

  /// An inventory list as (name, count), in slot order, duplicates merged.
  List<(String, int)> _list(String id, int count) {
    final out = <String, int>{};
    for (var i = 0; i < count; i++) {
      final name = _item(_a(id, i));
      if (name != null) out[name] = (out[name] ?? 0) + 1;
    }
    return [for (final e in out.entries) (e.key, e.value)];
  }

  List<(String, int)> get items => _list('items', 29);

  /// Items by group, as (id, name, count) in slot order, duplicates merged.
  Map<SmrpgItemGroup, List<(int, String, int)>> get itemGroups {
    final counts = <int, int>{};
    for (var i = 0; i < 29; i++) {
      final id = _a('items', i);
      if (id != null && id != 0xFF) counts[id] = (counts[id] ?? 0) + 1;
    }
    final out = {
      for (final g in SmrpgItemGroup.values) g: <(int, String, int)>[],
    };
    counts.forEach(
      (id, n) =>
          out[smrpgItemEffect(id).group]!.add((id, smrpgItemName(id), n)),
    );
    return out;
  }

  List<(String, int)> get equipment => _list('equipment', 30);

  /// Unequipped gear by slot (see [smrpgGear]), as (id, name, count) in slot
  /// order, duplicates merged. Ids missing from the table are left out.
  Map<SmrpgGearSlot, List<(int, String, int)>> get gear {
    final counts = <int, int>{};
    for (var i = 0; i < 30; i++) {
      final id = _a('equipment', i);
      if (id != null && smrpgGear.containsKey(id)) {
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    final out = {
      for (final g in SmrpgGearSlot.values) g: <(int, String, int)>[],
    };
    counts.forEach(
      (id, n) => out[smrpgGear[id]!.slot]!.add((id, smrpgItemName(id), n)),
    );
    return out;
  }

  List<(String, int)> get keyItems => _list('key_items', 15);

  /// Key items as (id, name, count), in slot order, duplicates merged.
  List<(int, String, int)> get keyItemIds {
    final counts = <int, int>{};
    for (var i = 0; i < 15; i++) {
      final id = _a('key_items', i);
      if (id != null && id != 0xFF) counts[id] = (counts[id] ?? 0) + 1;
    }
    return [
      for (final e in counts.entries) (e.key, smrpgItemName(e.key), e.value),
    ];
  }

  /// Characters in the party (up to 3), from the game's own list
  /// (`party_count`, `party_order`). It is in the SA-1's RAM, which only the
  /// built-in emulator reads; without it, from the battle party slots: a slot
  /// in use (see [_slotUsed]) names its character in
  /// `party_member` (record index). The slots are filled in battle and keep
  /// their values afterwards; before the first battle only character 0, who is
  /// always in the party. After the title demo those slots hold the demo's
  /// party until the first battle.
  ///
  /// The game reorders those slots (battle HUD order in battle, the menu's
  /// order when the menu opens), so the field view sorts them by
  /// [fieldOrder] to keep the cards still.
  List<SmrpgCharacter> get party {
    final ids = _partyList() ?? <int>[];
    if (ids.isEmpty) {
      for (var i = 0; i < 3; i++) {
        final flag = _a('party_slot', i);
        final id = _a('party_member', i);
        if (!_slotUsed(flag) || id == null) continue;
        if (id < smrpgCharacters.length && !ids.contains(id)) ids.add(id);
      }
    }
    if (ids.isEmpty) ids.add(0);
    ids.sort((a, b) => fieldOrder.indexOf(a).compareTo(fieldOrder.indexOf(b)));
    return [for (final i in ids) character(i)];
  }

  /// The active party from the game's list, or null when it can't be read or
  /// makes no sense (a count out of range, an unknown or repeated character).
  List<int>? _partyList() {
    final count = v['party_count'];
    if (count == null || count < 1 || count > smrpgCharacters.length) {
      return null;
    }
    final ids = <int>[];
    for (var i = 0; i < count && i < 3; i++) {
      final id = _a('party_order', i);
      if (id == null || id >= smrpgCharacters.length || ids.contains(id)) {
        return null;
      }
      ids.add(id);
    }
    return ids;
  }

  /// Field order of the party cards: character 0 first, then the others in the
  /// order they join (Mallow, Geno, Bowser, Toadstool), by index in
  /// [smrpgCharacters].
  static const fieldOrder = [0, 4, 3, 2, 1];

  /// Party members in battle. A battle slot holds a copy of the character's
  /// record, so its level, max HP and speed tell which character it is.
  List<SmrpgFighter> get battleParty {
    final out = <SmrpgFighter>[];
    for (var s = 0; s < 3; s++) {
      final flag = _a('party_slot', s);
      final hp = _a('party_hp', s);
      final max = _a('party_hp_max', s);
      if (!_slotUsed(flag) || hp == null || max == null) continue;
      out.add(
        SmrpgFighter(
          slot: s,
          hp: hp,
          hpMax: max,
          character: switch (_a('party_member', s)) {
            final id? when id < smrpgCharacters.length => id,
            _ => _whoIs(_a('party_level', s), max, _a('party_speed', s)),
          },
          defeated: hp == 0,
          // A downed member keeps no status worth showing.
          status: hp == 0 ? const [] : smrpgStatuses(_a('party_status', s)),
        ),
      );
    }
    return out;
  }

  /// A party slot is in use when it is 00h (standing) or C0h (down, 0 HP);
  /// 80h is empty. The same flags as the enemy slots.
  static bool _slotUsed(int? flag) =>
      flag != null && (flag & 0x80 == 0 || flag & 0xC0 == 0xC0);

  int? _whoIs(int? level, int maxHp, int? speed) {
    for (var i = 0; i < smrpgCharacters.length; i++) {
      if (_a('char_level', i) == level &&
          _a('char_hp_max', i) == maxHp &&
          _a('char_speed', i) == speed) {
        return i;
      }
    }
    return null;
  }

  /// Enemies in battle: slots 00h (alive) and C0h (defeated, kept with 0 HP
  /// until the battle ends). 80h is an empty slot, which can hold stale
  /// values from an earlier battle.
  List<SmrpgFighter> get enemies {
    final out = <SmrpgFighter>[];
    for (var s = 0; s < 8; s++) {
      final flag = _a('enemy_slot', s);
      final hp = _a('enemy_hp', s);
      final max = _a('enemy_hp_max', s);
      if (flag == null || hp == null || max == null || max == 0) continue;
      final defeated = flag & 0xC0 == 0xC0;
      if (flag & 0x80 != 0 && !defeated) continue;
      out.add(
        SmrpgFighter(
          slot: s,
          hp: defeated ? 0 : hp,
          hpMax: max,
          defeated: defeated,
          enemyId: _a('enemy_id', s),
          attack: _a('enemy_attack', s),
          defense: _a('enemy_defense', s),
        ),
      );
    }
    return out;
  }

  /// Coins for beating every enemy in this battle (from [smrpgEnemies];
  /// unknown monsters count 0). Matched the results screen on the Thor.
  int get battleCoins => enemies.fold(0, (n, e) => n + (e.enemy?.coins ?? 0));
}
