import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'dkc_icons.dart';
import 'dkc_widgets.dart';

/// Progress of one level, decoded by each game's panel (null = unknown).
class DkcLevelInfo {
  const DkcLevelInfo({
    required this.name,
    this.cleared,
    this.hasDkCoin = false,
    this.dkCoin,
    this.bonus = const [],
    this.kong,
    this.hasKong = true,
  });

  /// Boss levels have no KONG letters.
  final bool hasKong;

  final String name;

  /// KONG letters taken in the best recorded run (K 0x1, O 0x2, N 0x4,
  /// G 0x8); null when the level was never played with DSnes watching.
  final int? kong;
  final bool? cleared;

  /// [kong] as the loaded save knows it: the record is shown only when the
  /// level is not known to be uncleared, because a run that took the letters
  /// and was never saved (game reset, save reloaded) leaves it uncleared.
  int? get savedKong => cleared == false ? null : kong;
  final bool hasDkCoin;
  final bool? dkCoin;
  final List<bool?> bonus;

  int get bonusDone => bonus.where((b) => b == true).length;
}

class DkcWorldInfo {
  const DkcWorldInfo(this.name, this.levels);
  final String name;
  final List<DkcLevelInfo> levels;
}

/// One counter of the bottom bar (Kremkoins, lives...).
class DkcTotal {
  const DkcTotal(this.label, this.value, this.icon);
  final String label;
  final int? value;
  final Widget icon;
}

/// Bottom-screen layout shared by the Donkey Kong Country panels.
///
/// In a level ([current] set and not [onMap]): the level, its KONG letters,
/// DK Coin and bonus rooms. Otherwise: progress of every world, the current
/// one opened. [totals] are shown at the bottom.
///
/// Game terms (KONG, DK Coin, coin names, level and world names) stay as in
/// the original; every other string is translated.
class DkcProgressPanel extends StatelessWidget {
  const DkcProgressPanel({
    super.key,
    required this.worlds,
    required this.current,
    required this.onMap,
    required this.kong,
    required this.totals,
    this.bonusIcon = const DkcBarrelIcon(),
    this.bonusLabel,
  });

  final List<DkcWorldInfo> worlds;

  /// (world index, level index) of the level being played, if known.
  final (int, int)? current;
  final bool onMap;

  /// KONG letters of the current level.
  final Widget kong;
  final List<DkcTotal> totals;

  /// Icon of one bonus room (barrel, Bonus Coin...); greyed when not found.
  final Widget bonusIcon;

  /// Label of the bonus tile; defaults to the translated "Bonus".
  final String? bonusLabel;

  @override
  Widget build(BuildContext context) {
    final cur = current;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: onMap || cur == null
                ? _WorldsView(worlds: worlds, open: cur?.$1, bonusIcon: bonusIcon)
                : _LevelView(
                    world: worlds[cur.$1],
                    level: worlds[cur.$1].levels[cur.$2],
                    kong: kong,
                    bonusIcon: bonusIcon,
                    bonusLabel: bonusLabel ?? 'bonus'.tr,
                  ),
          ),
          const SizedBox(height: 12),
          _Totals(totals: totals),
        ],
      ),
    );
  }
}

class _LevelView extends StatelessWidget {
  const _LevelView({
    required this.world,
    required this.level,
    required this.kong,
    required this.bonusIcon,
    required this.bonusLabel,
  });

  final DkcWorldInfo world;
  final DkcLevelInfo level;
  final Widget kong;
  final Widget bonusIcon;
  final String bonusLabel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = level;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(world.name.toUpperCase(), textAlign: TextAlign.center, style: t.labelMedium?.copyWith(color: Snes.muted)),
          const SizedBox(height: 8),
          Text(level.name, textAlign: TextAlign.center, style: t.titleLarge?.copyWith(color: Snes.yellow)),
          const SizedBox(height: 8),
          Center(child: _ClearedBadge(cleared: p.cleared)),
          const SizedBox(height: 20),
          kong,
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (level.hasDkCoin)
                Expanded(
                  child: _Tile(
                    label: 'DK Coin',
                    lit: p.dkCoin == true,
                    value: p.dkCoin == null ? '?' : (p.dkCoin! ? 'yes'.tr : 'no'.tr),
                    child: DkcCoinIcon(DkcCoin.dk, size: 44, dim: p.dkCoin != true),
                  ),
                ),
              if (level.hasDkCoin && level.bonus.isNotEmpty) const SizedBox(width: 12),
              if (level.bonus.isNotEmpty)
                Expanded(
                  child: _Tile(
                    label: bonusLabel,
                    lit: p.bonusDone == level.bonus.length,
                    value: 'count_of'.trParams({
                      'n': level.bonus.every((b) => b == null) ? '?' : '${p.bonusDone}',
                      'total': '${level.bonus.length}',
                    }),
                    child: _BonusIcons(p.bonus, icon: bonusIcon, size: 40),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WorldsView extends StatelessWidget {
  const _WorldsView({required this.worlds, required this.open, required this.bonusIcon});

  final List<DkcWorldInfo> worlds;
  final int? open;
  final Widget bonusIcon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      children: [
        Text('dkc_progress'.tr.toUpperCase(), style: t.titleMedium?.copyWith(color: Snes.yellow)),
        const SizedBox(height: 10),
        for (var i = 0; i < worlds.length; i++) ...[
          _WorldRow(world: worlds[i], open: i == open, bonusIcon: bonusIcon),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _WorldRow extends StatelessWidget {
  const _WorldRow({required this.world, required this.open, required this.bonusIcon});

  final DkcWorldInfo world;
  final bool open;
  final Widget bonusIcon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final levels = world.levels;
    final cleared = levels.where((p) => p.cleared == true).length;
    final coins = [for (final l in levels) if (l.hasDkCoin) l.dkCoin];
    final bonusTotal = levels.fold<int>(0, (a, l) => a + l.bonus.length);
    final bonusDone = levels.fold<int>(0, (a, l) => a + l.bonusDone);
    final known = levels.any((p) => p.cleared != null);
    final kongLevels = levels.where((l) => l.hasKong).toList();
    final kongAll = kongLevels.where((l) => l.savedKong == 0x0F).length;
    final done = known && cleared == levels.length;
    return Container(
      decoration: Snes.panel(
        color: open ? Snes.surfaceHigh : Snes.surface,
        border: open ? Snes.blue : (done ? Snes.green : Snes.edge),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(world.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: t.bodyLarge?.copyWith(color: done ? Snes.green : Snes.text)),
              ),
              _Count(icon: const Icon(Icons.flag_rounded, size: 18, color: Snes.green), n: known ? cleared : null, total: levels.length),
              if (coins.isNotEmpty)
                _Count(icon: const DkcCoinIcon(DkcCoin.dk, size: 18), n: known ? coins.where((c) => c == true).length : null, total: coins.length),
              if (bonusTotal > 0)
                _Count(icon: SizedBox.square(dimension: 18, child: FittedBox(child: bonusIcon)), n: known ? bonusDone : null, total: bonusTotal),
              if (kongLevels.isNotEmpty)
                _Count(icon: const DkcLetter('K', lit: true, size: 18), n: kongAll, total: kongLevels.length),
            ],
          ),
          if (open)
            for (final l in levels)
              _LevelLine(
                level: l,
                bonusIcon: bonusIcon,
                dkCoinSlot: coins.isNotEmpty,
                bonusSlots: levels.fold<int>(0, (a, l) => l.bonus.length > a ? l.bonus.length : a),
              ),
        ],
      ),
    );
  }
}

/// One level of an open world. The KONG, DK Coin and bonus columns have
/// fixed widths so they line up from one level to the next.
class _LevelLine extends StatelessWidget {
  const _LevelLine({
    required this.level,
    required this.bonusIcon,
    required this.dkCoinSlot,
    required this.bonusSlots,
  });

  final DkcLevelInfo level;
  final Widget bonusIcon;
  final bool dkCoinSlot;
  final int bonusSlots;

  static const _kongWidth = 4 * 18.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = level;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(p.cleared == true ? Icons.check_box : Icons.check_box_outline_blank,
              size: 20, color: p.cleared == true ? Snes.green : Snes.edge),
          const SizedBox(width: 8),
          Expanded(
            child: Text(level.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
          ),
          SizedBox(
            width: _kongWidth,
            child: level.hasKong ? _KongMini(p.savedKong) : null,
          ),
          if (dkCoinSlot) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 20,
              child: level.hasDkCoin ? DkcCoinIcon(DkcCoin.dk, size: 20, dim: p.dkCoin != true) : null,
            ),
          ],
          if (bonusSlots > 0) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: bonusSlots * 22.0,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _BonusIcons(p.bonus, icon: bonusIcon, size: 18),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The four KONG letters of a level, lit when taken (see [DkcLevelInfo.kong]).
class _KongMini extends StatelessWidget {
  const _KongMini(this.bits);
  final int? bits;

  @override
  Widget build(BuildContext context) {
    const letters = ['K', 'O', 'N', 'G'];
    final b = bits ?? 0;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < 4; i++)
        SizedBox(
          width: 18,
          child: Center(child: DkcLetter(letters[i], lit: b & (1 << i) != 0, size: 16)),
        ),
    ]);
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.n, required this.total});

  final Widget icon;
  final int? n;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          icon,
          const SizedBox(width: 4),
          Text('${n ?? '?'}/$total', style: Theme.of(context).textTheme.bodyMedium),
        ]),
      );
}

class _BonusIcons extends StatelessWidget {
  const _BonusIcons(this.bonus, {required this.icon, required this.size});

  final List<bool?> bonus;
  final Widget icon;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final b in bonus)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: DkcDim(
                dim: b != true,
                child: SizedBox.square(dimension: size, child: FittedBox(child: icon)),
              ),
            ),
        ],
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.lit, required this.child, required this.value});

  final String label;
  final bool lit;
  final Widget child;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: Snes.panel(border: lit ? Snes.yellow : Snes.edge),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(label, style: t.labelMedium?.copyWith(color: Snes.muted)),
          const SizedBox(height: 10),
          SizedBox(height: 44, child: Center(child: child)),
          const SizedBox(height: 8),
          Text(value, style: t.bodyLarge),
        ],
      ),
    );
  }
}

class _ClearedBadge extends StatelessWidget {
  const _ClearedBadge({required this.cleared});
  final bool? cleared;

  @override
  Widget build(BuildContext context) {
    if (cleared == null) return const SizedBox.shrink();
    return InfoTag(
      cleared! ? 'dkc_cleared'.tr.toUpperCase() : 'dkc_not_cleared'.tr.toUpperCase(),
      cleared! ? Snes.green : Snes.muted,
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.totals});
  final List<DkcTotal> totals;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: Snes.panel(),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          for (final total in totals)
            Expanded(
              child: Column(
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox.square(dimension: 26, child: FittedBox(child: total.icon)),
                    const SizedBox(width: 6),
                    Text(dkcNum(total.value), style: t.bodyLarge),
                  ]),
                  Text(total.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: Snes.muted)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
