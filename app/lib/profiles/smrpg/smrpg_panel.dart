import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../game_profile.dart';
import 'smrpg_game.dart';
import 'smrpg_hp_delay.dart';
import 'smrpg_item_controller.dart';
import 'smrpg_items.dart';
import 'smrpg_sprite_controller.dart';

/// Which field page is shown, kept across the ~10 Hz rebuilds.
class SmrpgPanelController extends GetxController {
  final page = 0.obs;

  static const pages = 3;

  void next() => page.value = (page.value + 1) % pages;
  void previous() => page.value = (page.value + pages - 1) % pages;
}

/// Bottom-screen panel for SMRPG, without scrolling. The Thor's
/// lower screen is only about 540x470 dp, so the field view has two pages
/// (arrows or a horizontal swipe):
/// 1. party: coins, Frog Coins and Flowers (FP); each member's level, HP,
///    EXP, stats and equipment;
/// 2. inventory: items by what they do, and key items;
/// 3. equipment: unequipped weapons, armor and accessories, with who can
///    wear each.
/// In battle it shows the party's and every enemy's HP instead.
class SmrpgPanel extends StatelessWidget {
  const SmrpgPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const coin = Color(0xFFF5C02E);
  static const frog = Color(0xFF3DBA6A);
  static const flower = Color(0xFFF07AAE);
  static const hp = Color(0xFF5BD46A);
  static const enemyRed = Color(0xFFE5484D);
  static const status = Color(0xFFB79CFF);

  static SmrpgPanelController get _c => Get.isRegistered<SmrpgPanelController>()
      ? Get.find<SmrpgPanelController>()
      : Get.put(SmrpgPanelController(), permanent: true);

  static SmrpgSpriteController get _sprites =>
      Get.isRegistered<SmrpgSpriteController>()
      ? Get.find<SmrpgSpriteController>()
      : Get.put(SmrpgSpriteController(), permanent: true);

  @override
  Widget build(BuildContext context) {
    final s = SmrpgState(values);
    _sprites.ensureLoaded();
    final delay = Get.isRegistered<SmrpgHpDelay>()
        ? Get.find<SmrpgHpDelay>()
        : Get.put(SmrpgHpDelay(), permanent: true);
    if (s.inBattle) {
      // No item use or detail in battle: close a dialog left open.
      if (Get.isDialogOpen ?? false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Get.isDialogOpen ?? false) Get.back();
        });
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: Obx(() {
          delay.tick.value; // rebuild when a held-back HP is released
          return _BattleView(s: s, delay: delay);
        }),
      );
    }
    delay.reset();
    final c = _c;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) c.next();
        if (v > 200) c.previous();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        child: Obx(() {
          final page = c.page.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Nav(
                title: const [
                  'smrpg_party',
                  'smrpg_inventory',
                  'smrpg_equipment',
                ][page].tr,
                page: page,
                onPrevious: c.previous,
                onNext: c.next,
              ),
              const SizedBox(height: 6),
              if (page == 0) ...[
                _Resources(s: s),
                const SizedBox(height: 6),
                Expanded(child: _FieldView(s: s)),
              ] else if (page == 1)
                Expanded(child: _Inventory(s: s))
              else
                Expanded(child: _GearPage(s: s)),
            ],
          );
        }),
      ),
    );
  }
}

String _n(int? v) => v == null ? '?' : '$v';

class _Nav extends StatelessWidget {
  const _Nav({
    required this.title,
    required this.page,
    required this.onPrevious,
    required this.onNext,
  });

  final String title;
  final int page;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData i, VoidCallback f) => IconButton.filledTonal(
      onPressed: f,
      icon: Icon(i, size: 22),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 32),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
    return Row(
      children: [
        arrow(Icons.chevron_left_rounded, onPrevious),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Snes.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < SmrpgPanelController.pages; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == page ? 16 : 6,
                      height: 5,
                      decoration: BoxDecoration(
                        color: i == page ? SmrpgPanel.coin : Snes.edge,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        arrow(Icons.chevron_right_rounded, onNext),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding = const EdgeInsets.all(12)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Snes.surface,
      borderRadius: BorderRadius.circular(Snes.radius),
      border: Border.all(color: Snes.edge),
    ),
    child: child,
  );
}

/// Coins, Frog Coins and Flowers: shared by the whole party.
class _Resources extends StatelessWidget {
  const _Resources({required this.s});

  final SmrpgState s;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, Color color, String label, String value) =>
        Expanded(
          child: _Box(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(icon, color: color, size: 30),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Snes.muted, fontSize: 13),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          style: TextStyle(
                            color: Snes.text,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        tile(
          Icons.monetization_on_rounded,
          SmrpgPanel.coin,
          'smrpg_coins'.tr,
          _n(s.coins),
        ),
        const SizedBox(width: 8),
        tile(
          Icons.toll_rounded,
          SmrpgPanel.frog,
          'smrpg_frog_coins'.tr,
          _n(s.frogCoins),
        ),
        const SizedBox(width: 8),
        tile(
          Icons.local_florist_rounded,
          SmrpgPanel.flower,
          'smrpg_flowers'.tr,
          '${_n(s.fp)} / ${_n(s.fpMax)}',
        ),
      ],
    );
  }
}

class _HpBar extends StatelessWidget {
  const _HpBar({required this.fraction, required this.color, this.height = 14});

  final double fraction;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: LinearProgressIndicator(
      value: fraction,
      minHeight: height,
      color: color,
      backgroundColor: Snes.surfaceHigh,
    ),
  );
}

double _fraction(int? hp, int? max) => hp == null || max == null || max <= 0
    ? 0
    : (hp / max).clamp(0, 1).toDouble();

/// Up to three party members side by side, like the game's own menu.
class _FieldView extends StatelessWidget {
  const _FieldView({required this.s});

  final SmrpgState s;

  @override
  Widget build(BuildContext context) {
    final party = s.party;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < party.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          // A lone character keeps a third of the width instead of
          // stretching over the whole screen.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: _CharacterCard(c: party[i]),
            ),
          ),
        ],
      ],
    );
  }
}

/// A character card: name and level, HP, EXP, the five stats and the
/// equipment. It shrinks to fit when the screen is short.
class _CharacterCard extends StatelessWidget {
  const _CharacterCard({required this.c});

  final SmrpgCharacter c;

  @override
  Widget build(BuildContext context) {
    Widget stat(String key, int? v) => Row(
      children: [
        Expanded(
          child: Text(
            key.tr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Snes.muted, fontSize: 13),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          _n(v),
          style: TextStyle(
            color: Snes.text,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    Widget gear(IconData icon, String? name) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Snes.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              name ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: name == null ? Snes.muted : Snes.text,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
    return _Box(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: box.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    _Sprite(index: c.index, height: 30),
                    // Shrinks a long name (Toadstool, Bowser beside a wide
                    // sprite) instead of cutting it.
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          c.name,
                          maxLines: 1,
                          style: TextStyle(
                            color: Snes.text,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'smrpg_level'.trParams({'level': _n(c.level)}),
                      style: TextStyle(
                        color: Snes.lavender,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _HpBar(
                        fraction: _fraction(c.hp, c.hpMax),
                        color: SmrpgPanel.hp,
                        height: 10,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_n(c.hp)}/${_n(c.hpMax)}',
                      style: TextStyle(
                        color: Snes.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'smrpg_exp'.trParams({'exp': _n(c.exp)}),
                  style: TextStyle(color: Snes.muted, fontSize: 13),
                ),
                Divider(height: 12, color: Snes.edge),
                for (final (key, v) in [
                  ('smrpg_speed', c.speed),
                  ('smrpg_attack', c.attack),
                  ('smrpg_defense', c.defense),
                  ('smrpg_mag_attack', c.magAttack),
                  ('smrpg_mag_defense', c.magDefense),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: stat(key, v),
                  ),
                Divider(height: 12, color: Snes.edge),
                gear(Icons.gavel_rounded, c.weapon),
                gear(Icons.checkroom_rounded, c.armor),
                gear(Icons.diamond_outlined, c.accessory),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Inventory page. Items are grouped by what they do (HP, FP, revive,
/// attack, other); recovery items can be tapped to use them with the in-app
/// emulator. Key items come last.
class _Inventory extends StatelessWidget {
  const _Inventory({required this.s});

  final SmrpgState s;

  static SmrpgItemController get _c => Get.isRegistered<SmrpgItemController>()
      ? Get.find<SmrpgItemController>()
      : Get.put(SmrpgItemController(), permanent: true);

  static const _groups = [
    (SmrpgItemGroup.hp, 'smrpg_group_hp', SmrpgPanel.hp),
    (SmrpgItemGroup.fp, 'smrpg_group_fp', SmrpgPanel.flower),
    (SmrpgItemGroup.fpMax, 'smrpg_group_fp_max', Color(0xFFF0904A)),
    (SmrpgItemGroup.revive, 'smrpg_group_revive', SmrpgPanel.coin),
    (SmrpgItemGroup.attack, 'smrpg_group_attack', SmrpgPanel.enemyRed),
    (SmrpgItemGroup.other, 'smrpg_group_other', Color(0xFF9D99A8)),
  ];

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final groups = s.itemGroups;
    final canUse = c.inAppEmulator;
    final keys = s.keyItemIds;
    return _Box(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _TileGrid(
              // One grid in group order; the colour mark tells the group
              // (legend above), so short groups do not take a row each.
              header: Wrap(
                spacing: 12,
                runSpacing: 2,
                children: [
                  for (final (g, key, color) in _groups)
                    if (groups[g]!.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            key.tr,
                            style: TextStyle(
                              color: color,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                ],
              ),
              sections: [
                if (groups.values.any((l) => l.isNotEmpty))
                  (
                    null,
                    Snes.text,
                    [
                      for (final (g, key, color) in _groups)
                        for (final (id, name, n) in groups[g]!)
                          _Tile(
                            label: name,
                            count: n,
                            color: color,
                            onTap: canUse && smrpgItemEffect(id).fieldUse
                                ? () => _choose(id, name)
                                : null,
                            onLongPress: () => _ItemDetail.show(
                              id: id,
                              name: name,
                              count: n,
                              kind: key.tr,
                              color: color,
                              onUse: canUse && smrpgItemEffect(id).fieldUse
                                  ? () => _choose(id, name)
                                  : null,
                            ),
                          ),
                    ],
                  ),
                if (keys.isNotEmpty)
                  (
                    'smrpg_key_items'.tr,
                    Snes.lavender,
                    [
                      for (final (id, name, n) in keys)
                        _Tile(
                          label: name,
                          count: n,
                          color: Snes.edge,
                          onLongPress: () => _ItemDetail.show(
                            id: id,
                            name: name,
                            count: n,
                            kind: 'smrpg_detail_key_item'.tr,
                            color: Snes.lavender,
                          ),
                        ),
                    ],
                  ),
              ],
              columns: 3,
            ),
          ),
          const SizedBox(height: 4),
          Obx(
            () => Text(
              c.message.value?.tr ??
                  '${(canUse ? 'smrpg_tap_to_use' : 'smrpg_use_emu_only').tr}'
                      '  ·  ${'smrpg_detail_hint'.tr}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Snes.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  /// Asks which ally gets a single-target item (or confirms a party or FP
  /// item), then uses it.
  void _choose(int id, String name) {
    final effect = smrpgItemEffect(id);
    final party = s.party;
    final hpItem = effect.group == SmrpgItemGroup.hp;
    Get.dialog(
      AlertDialog(
        title: Text(name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hpItem && !effect.party)
              for (final m in party)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FilledButton.tonal(
                    onPressed: () {
                      Get.back();
                      _c.use(id, [m.index]);
                    },
                    child: Text('${m.name}  ${_n(m.hp)}/${_n(m.hpMax)}'),
                  ),
                )
            else
              FilledButton(
                onPressed: () {
                  Get.back();
                  _c.use(id, [for (final m in party) m.index]);
                },
                child: Text(
                  (hpItem
                          ? 'smrpg_use_party'
                          : effect.group == SmrpgItemGroup.fpMax
                          ? 'smrpg_use_fp_max'
                          : 'smrpg_use_fp')
                      .trParams({'fp': '${_n(s.fp)}/${_n(s.fpMax)}'}),
                ),
              ),
          ],
        ),
        actions: [TextButton(onPressed: Get.back, child: Text('cancel'.tr))],
      ),
    );
  }
}

/// Scales its child down to fit the box (never up).
class _Fit extends StatelessWidget {
  const _Fit({required this.child, this.alignment = Alignment.topLeft});

  final Widget child;

  /// Where the scaled-down child sits in the box.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(width: box.maxWidth, child: child),
    ),
  );
}

/// Sections of same-width tiles, [columns] to a row, scrolling when they
/// do not fit.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.sections, required this.columns, this.header});

  /// (title or none, colour, tiles).
  final List<(String?, Color, List<Widget>)> sections;
  final int columns;

  /// Shown above the sections (a legend).
  final Widget? header;

  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    if (sections.isEmpty) {
      return Text('—', style: TextStyle(color: Snes.muted, fontSize: 13));
    }
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - _gap * (columns - 1)) / columns;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (header != null) ...[header!, const SizedBox(height: 6)],
              for (final (i, (title, color, tiles)) in sections.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '$title  ·  ${tiles.length}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Wrap(
                  spacing: _gap,
                  runSpacing: _gap,
                  children: [
                    for (final t in tiles) SizedBox(width: w, child: t),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// An inventory entry: a colour mark, the name, how many and, for gear,
/// who can wear it. Tappable (highlighted) when [onTap] is set.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.count,
    required this.color,
    this.onTap,
    this.onLongPress,
    this.wearers,
  });

  final String label;
  final int count;
  final Color color;
  final VoidCallback? onTap;

  /// Shows what the entry does (see [_ItemDetail]).
  final VoidCallback? onLongPress;

  /// Character indexes who can wear this gear; all five show "Everyone".
  final List<int>? wearers;

  @override
  Widget build(BuildContext context) {
    final usable = onTap != null;
    final who = wearers;
    return Material(
      color: usable ? color.withValues(alpha: 0.18) : Snes.surfaceHigh,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: who == null ? 34 : 48,
          padding: const EdgeInsets.fromLTRB(0, 0, 8, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: usable ? color : Snes.edge),
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                margin: const EdgeInsets.fromLTRB(4, 6, 6, 6),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Snes.text,
                        fontSize: 13,
                        fontWeight: usable ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (who != null) ...[
                      const SizedBox(height: 2),
                      if (who.length == smrpgCharacters.length)
                        Text(
                          'smrpg_gear_everyone'.tr,
                          style: TextStyle(color: Snes.muted, fontSize: 11),
                        )
                      else
                        Row(
                          children: [
                            for (final i in who) _Sprite(index: i, height: 16),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
              if (count > 1)
                Text(
                  '×$count',
                  style: TextStyle(
                    color: Snes.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gear page: unequipped weapons, armor and accessories side by side, each
/// with who can wear it (see [smrpgGear]).
class _GearPage extends StatelessWidget {
  const _GearPage({required this.s});

  final SmrpgState s;

  static const _slots = [
    (SmrpgGearSlot.weapon, 'smrpg_gear_weapons', SmrpgPanel.enemyRed),
    (SmrpgGearSlot.armor, 'smrpg_gear_armor', Color(0xFF5B9BF0)),
    (SmrpgGearSlot.accessory, 'smrpg_gear_accessories', SmrpgPanel.coin),
  ];

  @override
  Widget build(BuildContext context) {
    final gear = s.gear;
    return _Box(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _columns(gear)),
          const SizedBox(height: 4),
          Text(
            'smrpg_detail_hint'.tr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Snes.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _columns(Map<SmrpgGearSlot, List<(int, String, int)>> gear) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (slot, key, color)) in _slots.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _TileGrid(
              columns: 1,
              sections: [
                (
                  key.tr,
                  color,
                  [
                    for (final (id, name, n) in gear[slot]!)
                      _Tile(
                        label: name,
                        count: n,
                        color: color,
                        wearers: smrpgGear[id]!.wearers,
                        onLongPress: () => _ItemDetail.show(
                          id: id,
                          name: name,
                          count: n,
                          kind: key.tr,
                          color: color,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// What an inventory or gear entry does, shown on a long press: its kind,
/// a description (own wording from the item's in-game description), and for
/// gear who can wear it, the stats it changes and what it protects from.
class _ItemDetail extends StatelessWidget {
  const _ItemDetail({
    required this.id,
    required this.name,
    required this.count,
    required this.kind,
    required this.color,
  });

  final int id;
  final String name;
  final int count;
  final String kind;
  final Color color;

  static void show({
    required int id,
    required String name,
    required int count,
    required String kind,
    required Color color,
    VoidCallback? onUse,
  }) {
    Get.dialog(
      AlertDialog(
        title: Text(count > 1 ? '$name  ×$count' : name),
        content: SingleChildScrollView(
          child: _ItemDetail(
            id: id,
            name: name,
            count: count,
            kind: kind,
            color: color,
          ),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: Text('smrpg_detail_close'.tr)),
          if (onUse != null)
            FilledButton(
              onPressed: () {
                Get.back();
                onUse();
              },
              child: Text('smrpg_detail_use'.tr),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final descKey = 'smrpg_item_desc_$id';
    final desc = descKey.tr;
    final gear = smrpgGear[id];
    final text = TextStyle(color: Snes.text, fontSize: 14);
    final muted = TextStyle(color: Snes.muted, fontSize: 13);
    String names(Iterable<String> keys) => keys.map((k) => k.tr).join(', ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            border: Border.all(color: color.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            gear == null ? kind : 'smrpg_gear_slot_${gear.slot.name}'.tr,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (desc != descKey) ...[
          const SizedBox(height: 8),
          Text(desc, style: text),
        ],
        if (gear != null) ...[
          const SizedBox(height: 14),
          _label('smrpg_detail_wearers'),
          const SizedBox(height: 6),
          // All five, the ones who cannot wear it dimmed, so the row keeps
          // its shape from one piece to the next.
          Row(
            children: [
              for (var i = 0; i < smrpgCharacters.length; i++)
                Expanded(
                  child: _Wearer(index: i, can: gear.wearers.contains(i)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _label('smrpg_detail_stats'),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Snes.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(children: _stats(gear, text, muted)),
          ),
          if (gear.noKo) ...[
            const SizedBox(height: 6),
            Text('smrpg_detail_no_ko'.tr, style: text),
          ],
          if (gear.statusImmune.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'smrpg_detail_status_immune'.trParams({
                'list': names([
                  for (final i in gear.statusImmune)
                    'smrpg_status_${SmrpgStatus.values[i].name}',
                ]),
              }),
              style: text,
            ),
          ],
          for (final (key, list) in [
            ('smrpg_detail_element_immune', gear.elementImmune),
            ('smrpg_detail_element_resist', gear.elementResist),
          ])
            if (list.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                key.trParams({
                  'list': names([
                    for (final e in list) 'smrpg_element_${smrpgElements[e]}',
                  ]),
                }),
                style: text,
              ),
            ],
        ],
      ],
    );
  }

  static Widget _label(String key) => Text(
    key.tr.toUpperCase(),
    style: TextStyle(
      color: Snes.muted,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    ),
  );

  static List<Widget> _stats(SmrpgGear g, TextStyle text, TextStyle muted) {
    final stats = [
      ('smrpg_speed', g.speed),
      ('smrpg_attack', g.attack),
      ('smrpg_defense', g.defense),
      ('smrpg_mag_attack', g.magAttack),
      ('smrpg_mag_defense', g.magDefense),
    ].where((s) => s.$2 != 0);
    if (stats.isEmpty) return [Text('smrpg_detail_no_stats'.tr, style: muted)];
    return [
      for (final (key, v) in stats)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(key.tr, style: muted)),
              Text(
                v > 0 ? '+$v' : '$v',
                style: TextStyle(
                  color: v > 0 ? SmrpgPanel.hp : SmrpgPanel.enemyRed,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// A character in the gear detail: sprite over name, dimmed with a muted
/// card when they cannot wear the piece.
class _Wearer extends StatelessWidget {
  const _Wearer({required this.index, required this.can});

  final int index;
  final bool can;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: can ? 1 : 0.3,
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: can ? SmrpgPanel.hp.withValues(alpha: 0.12) : Snes.surfaceHigh,
        border: Border.all(
          color: can ? SmrpgPanel.hp.withValues(alpha: 0.7) : Snes.edge,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 30,
            child: Center(child: _Sprite(index: index, height: 28, gap: 0)),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              smrpgCharacters[index],
              maxLines: 1,
              style: TextStyle(
                color: Snes.text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _BattleView extends StatelessWidget {
  const _BattleView({required this.s, required this.delay});

  final SmrpgState s;
  final SmrpgHpDelay delay;

  /// [f] with the HP the player should see now (see [SmrpgHpDelay]).
  SmrpgFighter _held(String kind, SmrpgFighter f) {
    final hp = delay.hp('$kind.${f.slot}', f.hp, f.hpMax);
    return hp == f.hp ? f : f.withHp(hp);
  }

  @override
  Widget build(BuildContext context) {
    final party = [for (final f in s.battleParty) _held('party', f)];
    final enemies = [for (final f in s.enemies) _held('enemy', f)];
    final coins = s.battleCoins;
    final twoColumns = enemies.length > 4;
    Widget title(String key, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              key.tr,
              style: TextStyle(
                color: Snes.lavender,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    Widget enemy(int i) => i < enemies.length
        ? _FighterRow(
            name:
                enemies[i].enemy?.name ??
                'smrpg_enemy'.trParams({'n': '${enemies[i].slot + 1}'}),
            f: enemies[i],
            color: SmrpgPanel.enemyRed,
            detail: _enemyDetail(enemies[i]),
            enemySprite: enemies[i].enemyId,
            stacked: twoColumns,
          )
        : const SizedBox();
    return _Fit(
      // Centred when a long battle (statuses, many enemies) is scaled down.
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The battle keeps its own FP ($7FF8B1 is not live here).
          title(
            'smrpg_party',
            trailing: s.battleFp == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_florist_rounded,
                        size: 16,
                        color: SmrpgPanel.flower,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'smrpg_battle_fp'.trParams({
                          'fp': '${s.battleFp}',
                          'max': '${s.fpMax}',
                        }),
                        style: TextStyle(
                          color: SmrpgPanel.flower,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
          for (final f in party)
            _FighterRow(
              name: f.character == null ? '?' : smrpgCharacters[f.character!],
              f: f,
              color: SmrpgPanel.hp,
              sprite: f.character,
              detail: [
                for (final st in f.status) 'smrpg_status_${st.name}'.tr,
              ].join('  ·  '),
              detailColor: SmrpgPanel.status,
            ),
          const SizedBox(height: 8),
          title(
            'smrpg_enemies',
            trailing: Text(
              // Coins only: the EXP the game awards is not the sum of
              // the enemies' EXP (2 for two Goombas and a Spikey, 1 each).
              'smrpg_battle_coins'.trParams({'coins': '$coins'}),
              style: TextStyle(
                color: SmrpgPanel.coin,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // Up to 8 enemies: two columns when there are more than 4.
          for (var i = 0; i < enemies.length; i += twoColumns ? 2 : 1)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: enemy(i)),
                if (twoColumns) ...[
                  const SizedBox(width: 6),
                  Expanded(child: enemy(i + 1)),
                ],
              ],
            ),
        ],
      ),
    );
  }

  /// "ATK 3 · DEF 3 · 1 EXP · 2 coins · Honey Syrup / rare item".
  static String _enemyDetail(SmrpgFighter f) {
    final info = f.enemy;
    final drops = [
      if (info?.item case final id?) smrpgItemName(id),
      if (info?.rareItem case final id?) smrpgItemName(id),
    ];
    return [
      if (f.attack != null) 'smrpg_atk_short'.trParams({'n': '${f.attack}'}),
      if (f.defense != null) 'smrpg_def_short'.trParams({'n': '${f.defense}'}),
      if (info != null) 'smrpg_exp_short'.trParams({'n': '${info.exp}'}),
      if (info != null && info.coins > 0)
        (info.coins == 1 ? 'smrpg_coin_one' : 'smrpg_coins_short').trParams({
          'n': '${info.coins}',
        }),
      if (drops.isNotEmpty) drops.join(' / '),
    ].join('  ·  ');
  }
}

class _FighterRow extends StatelessWidget {
  const _FighterRow({
    required this.name,
    required this.f,
    required this.color,
    this.detail,
    this.detailColor,
    this.sprite,
    this.enemySprite,
    this.stacked = false,
  });

  final String name;
  final SmrpgFighter f;
  final Color color;

  /// Party member whose sprite goes before the name.
  final int? sprite;

  /// Monster id whose battle sprite goes before the name.
  final int? enemySprite;

  /// Small second line (enemy stats and rewards).
  final String? detail;

  /// Colour of [detail]; muted when null.
  final Color? detailColor;

  /// HP bar on its own line under the name, for the narrow two-column
  /// enemy list, so the name gets the whole width.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Snes.text,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    );
    final nameRow = Row(
      children: [
        if (sprite != null) _Sprite(index: sprite!, height: 24),
        if (enemySprite != null)
          // Smaller in the two-column list, which is taller than one.
          _Sprite(index: enemySprite!, height: stacked ? 24 : 30, enemy: true),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: _Box(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Opacity(
          opacity: f.defeated ? 0.4 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked) ...[
                Row(
                  children: [
                    Expanded(child: nameRow),
                    const SizedBox(width: 6),
                    Text('${f.hp}/${f.hpMax}', style: style),
                  ],
                ),
                const SizedBox(height: 4),
                _HpBar(fraction: f.fraction, color: color, height: 8),
              ] else
                Row(
                  children: [
                    Expanded(flex: 4, child: nameRow),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 4,
                      child: _HpBar(
                        fraction: f.fraction,
                        color: color,
                        height: 10,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 3,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text('${f.hp}/${f.hpMax}', style: style),
                      ),
                    ),
                  ],
                ),
              if (detail != null && detail!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: detailColor ?? Snes.muted,
                      fontSize: 12,
                      fontWeight: detailColor == null
                          ? FontWeight.normal
                          : FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A party member's menu sprite or an enemy's battle sprite from the
/// player's ROM (see
/// [SmrpgSpriteController]), drawn with sharp pixels; nothing until it is
/// loaded.
class _Sprite extends StatelessWidget {
  const _Sprite({
    required this.index,
    required this.height,
    this.enemy = false,
    this.gap = 6,
  });

  /// Character index, or monster id with [enemy].
  final int index;
  final double height;
  final bool enemy;

  /// Space after the sprite.
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<SmrpgSpriteController>()) return const SizedBox();
    final c = Get.find<SmrpgSpriteController>();
    return Obx(() {
      if (enemy) c.ensureEnemy(index);
      final image = enemy ? c.enemies[index] : c.party[index];
      if (image == null) return const SizedBox();
      return Padding(
        padding: EdgeInsets.only(right: gap),
        child: SizedBox(
          height: height,
          width: height * image.width / image.height,
          child: RawImage(
            image: image,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
        ),
      );
    });
  }
}
