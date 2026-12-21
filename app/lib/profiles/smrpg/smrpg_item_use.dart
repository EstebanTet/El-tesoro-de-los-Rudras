/// Using a recovery item from the bottom screen (in-app emulator, outside
/// battle): pure logic that turns the current WRAM bytes into the bytes to
/// write, so it can be tested without the emulator.
library;

import 'dart:typed_data';

import 'smrpg_items.dart';

/// Bytes to write at a WRAM offset.
typedef WramPatch = ({int offset, Uint8List bytes});

/// The WRAM block an item use reads and writes: $7FF800 (character records)
/// to $7FF8B4 (Frog Coins), see assets/profiles/smrpg.json.
abstract final class SmrpgBlock {
  static const offset = 0x1F800; // $7FF800 in WRAM
  static const length = 0xB5;
  static const record = 20;
  static const hp = 0x01;
  static const hpMax = 0x03;
  static const items = 0x82;
  static const itemSlots = 29;
  static const fp = 0xB1;
  static const fpMax = 0xB2;
  static const empty = 0xFF;

  /// Highest max FP ($7FF8B2, Yoshifanatic1's RAM map L8).
  static const fpLimit = 99;
}

/// Patches that use one [itemId] on [targets] (character record indexes;
/// every party member for a party item). Null when it would do nothing:
/// not in the inventory, not usable on the field, everyone already full,
/// or a target is down (0 HP).
List<WramPatch>? smrpgUseItem(Uint8List block, int itemId, List<int> targets) {
  final effect = smrpgItemEffect(itemId);
  if (!effect.fieldUse || block.length < SmrpgBlock.length) return null;
  final slot = _slotOf(block, itemId);
  if (slot == null) return null;
  final out = <WramPatch>[];
  switch (effect.group) {
    case SmrpgItemGroup.hp:
      if (targets.isEmpty) return null;
      for (final t in targets) {
        final at = t * SmrpgBlock.record;
        final hp = _u16(block, at + SmrpgBlock.hp);
        final max = _u16(block, at + SmrpgBlock.hpMax);
        if (hp == 0 && !effect.party) return null; // downed: needs a revive
        if (hp == 0 || hp >= max) continue;
        final next = effect.amount == null
            ? max
            : (hp + effect.amount!).clamp(0, max);
        out.add((
          offset: SmrpgBlock.offset + at + SmrpgBlock.hp,
          bytes: Uint8List.fromList([next & 0xFF, next >> 8]),
        ));
      }
    case SmrpgItemGroup.fp:
      final fp = block[SmrpgBlock.fp];
      final max = block[SmrpgBlock.fpMax];
      if (fp >= max) return null;
      final next = effect.amount == null
          ? max
          : (fp + effect.amount!).clamp(0, max);
      out.add((
        offset: SmrpgBlock.offset + SmrpgBlock.fp,
        bytes: Uint8List.fromList([next]),
      ));
    case SmrpgItemGroup.fpMax:
      final fp = block[SmrpgBlock.fp];
      final max = block[SmrpgBlock.fpMax];
      if (max >= SmrpgBlock.fpLimit) return null;
      final nextMax = (max + effect.amount!).clamp(0, SmrpgBlock.fpLimit);
      final nextFp = (fp + nextMax - max).clamp(0, nextMax);
      out.add((
        offset: SmrpgBlock.offset + SmrpgBlock.fp,
        bytes: Uint8List.fromList([nextFp, nextMax]),
      ));
    default:
      return null;
  }
  if (out.isEmpty) return null;
  out.add((
    offset: SmrpgBlock.offset + SmrpgBlock.items,
    bytes: _withoutSlot(block, slot),
  ));
  return out;
}

int? _slotOf(Uint8List b, int id) {
  for (var i = 0; i < SmrpgBlock.itemSlots; i++) {
    if (b[SmrpgBlock.items + i] == id) return i;
  }
  return null;
}

int _u16(Uint8List b, int at) => b[at] | (b[at + 1] << 8);

/// The item list with [slot] removed and the rest moved up, as the game
/// keeps it (items first, then FFh).
Uint8List _withoutSlot(Uint8List b, int slot) {
  final list = [
    for (var i = 0; i < SmrpgBlock.itemSlots; i++)
      if (i != slot) b[SmrpgBlock.items + i],
    SmrpgBlock.empty,
  ];
  return Uint8List.fromList(list);
}
