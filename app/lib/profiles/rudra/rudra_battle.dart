import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../../ui/touchable.dart';
import 'rudra_mantras.dart';

class RudraEnemy {
  const RudraEnemy(this.name, this.level, this.hp, this.hpMax, this.element, this.place, [this.art = 0]);

  /// Empty when this version's letters are not known.
  final String name;
  final int level, hp, hpMax;

  /// Bit of its element (see [rudraElement]); 0 for none.
  final int element;

  /// Where the game has it, for its cursor.
  final int place;

  /// Number of its drawing (RudraFigure); 0 for none.
  final int art;
}

class RudraMantra {
  const RudraMantra(this.number, this.name, this.element, this.power, this.cost, this.all, [this.about = '', this.tone = 0, this.castable = false, this.effect = 0, this.halves = 0]);

  /// Place in the player's list, from 1.
  final int number;
  final String name;
  /// The element is 0 when it does no harm.
  final int element, power, cost;
  final bool all;

  /// What it does, in the game's own words. Empty with the Japanese game.
  final String about;

  /// What it is about: see [rudraTone].
  final int tone;

  /// Out of battles too, as the game's menu tells it.
  final bool castable;

  /// At what it is strong: 1 harm, 2 cure, 3 help, 4 hinder; 0 when it just works or does not.
  final int effect;

  /// How strong, from the numbers of the game: half stars, from 1 to 10 (strengthOf in rudra_battle.cpp).
  final int halves;

  String get target => (all ? 'rudra_all' : 'rudra_one').tr;

  String get label => name.isEmpty ? 'rudra_mantra_n'.trParams({'n': '$number'}) : name;

  /// They do the same thing, more or less strong: a mantra that brings back to life is not compared with one that heals.
  bool sameAs(RudraMantra o) => tone == o.tone && effect == o.effect && about == o.about;

  /// And to as many.
  bool like(RudraMantra o) => sameAs(o) && all == o.all;

  /// Does as much for less, or more for the same.
  bool beats(RudraMantra o) => like(o) && power >= o.power && cost <= o.cost && (power > o.power || cost < o.cost);

  /// What it does for each MP; 0 for those that do not go by strength.
  double get worth => halves == 0 ? 0 : power / (cost < 1 ? 1 : cost);

  /// Those of the list or the ones put aside ('z').
  static List<RudraMantra> parse(String? text, [String what = 'm']) => [
        for (final f in (text ?? '').split('\n').map((l) => l.split('\t')))
          if (f[0] == what && f.length >= 8)
            RudraMantra(int.tryParse(f[1]) ?? 0, f[2], int.tryParse(f[3]) ?? 0, int.tryParse(f[4]) ?? 0,
                int.tryParse(f[5]) ?? 0, f[6] == '1', f[7],
                f.length > 8 ? int.tryParse(f[8]) ?? 0 : int.tryParse(f[3]) ?? 0, f.length > 9 && f[9] == '1',
                f.length > 11 ? int.tryParse(f[10]) ?? 0 : 0, f.length > 11 ? int.tryParse(f[11]) ?? 0 : 0)
      ];
}

/// The mantras by what they are about, in the order of [rudraToneOrder]; those of none at the end. In each, the
/// strongest first and, of those alike, the cheapest; with [worth], first those that do more for each MP.
/// The game's own list stays as it is.
List<(int, List<RudraMantra>)> rudraByTone(List<RudraMantra> mantras, {bool worth = false}) {
  final kinds = <int, List<RudraMantra>>{for (final tone in rudraToneOrder) tone: [], 0: []};
  for (final m in mantras) {
    (kinds[m.tone] ?? kinds[0]!).add(m);
  }
  int order(RudraMantra a, RudraMantra b) => worth && a.worth != b.worth
      ? b.worth.compareTo(a.worth)
      : a.halves != b.halves
      ? b.halves - a.halves
      : a.power != b.power
          ? b.power - a.power
          : a.cost != b.cost
              ? a.cost - b.cost
              : a.number - b.number;
  return [
    for (final MapEntry(key: tone, value: some) in kinds.entries)
      if (some.isNotEmpty) (tone, some..sort(order)),
  ];
}

/// The game keeps an element as a bit, in the order of [rudraOpposites].
RudraElement? rudraElement(int bit) {
  for (var i = 0; i < 6; i++) {
    if (bit & 1 << i != 0) return i.isEven ? rudraOpposites[i ~/ 2].$1 : rudraOpposites[i ~/ 2].$2;
  }
  return null;
}

/// The element that does more harm to one of `bit`.
int rudraWeakness(int bit) => (bit & 0x2a) >> 1 | (bit & 0x15) << 1;

/// The battle going on, from the emulator (rudra_battle.cpp).
class RudraBattle {
  const RudraBattle(this.enemies, this.mantras, [this.party = const {}]);

  final List<RudraEnemy> enemies;
  final List<RudraMantra> mantras;

  /// Numbers of the drawings of the party (RudraFigure), by their slot.
  final Map<int, int> party;

  /// Null out of battle.
  static RudraBattle? parse(String? text) {
    final enemies = <RudraEnemy>[];
    final drawn = <int, int>{};
    for (final line in (text ?? '').split('\n')) {
      final f = line.split('\t');
      int n(int i) => int.tryParse(f[i]) ?? 0;
      if (f[0] == 'p' && f.length == 3) drawn[n(1)] = n(2);
      if (f[0] == 'e' && f.length == 7) enemies.add(RudraEnemy(f[1], n(2), n(3), n(4), n(5), n(6)));
    }
    return enemies.isEmpty
        ? null
        : RudraBattle([
            for (final e in enemies) RudraEnemy(e.name, e.level, e.hp, e.hpMax, e.element, e.place, drawn[e.place + 4] ?? 0)
          ], RudraMantra.parse(text), drawn);
  }

  /// The player's mantras the enemy is weak to, strongest first, each once.
  List<RudraMantra> against(RudraEnemy enemy) {
    final weak = rudraWeakness(enemy.element);
    final names = <String>{};
    final found = [
      for (final m in mantras)
        if (m.element & weak != 0 && (m.name.isEmpty || names.add(m.name))) m
    ];
    return found..sort((a, b) => a.power != b.power ? b.power - a.power : a.cost - b.cost);
  }
}

class RudraBattleView extends StatelessWidget {
  const RudraBattleView({super.key, required this.battle, this.orders, this.auto = false, this.onAuto, this.numbers = true, this.onNumbers, this.life = true, this.onLife, this.weakness = true, this.onWeakness});

  /// The menu to touch, while the game asks for something.
  final Widget? orders;

  /// Whether the party fights by itself.
  final bool auto;
  final ValueChanged<bool>? onAuto;

  /// Whether the enemies' life is also told in figures.
  final bool numbers;
  final ValueChanged<bool>? onNumbers;

  /// Whether the life of the enemies is shown.
  final bool life;
  final ValueChanged<bool>? onLife;

  /// Whether what they are weak to is told.
  final bool weakness;
  final ValueChanged<bool>? onWeakness;

  final RudraBattle? battle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final b = battle;
    // What the game itself never tells.
    final reveal = onLife == null || onWeakness == null
        ? null
        : Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, children: [
            Text('rudra_reveal'.tr, style: t.bodyLarge?.copyWith(color: Snes.muted)),
            _Check('rudra_foe_life'.tr, on: life, onChanged: onLife!),
            _Check('rudra_foe_weak'.tr, on: weakness, onChanged: onWeakness!),
          ]);
    if (b == null) {
      return Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('rudra_battle_none'.tr,
                textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
            if (onAuto != null) ...[
              const SizedBox(height: 28),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: RudraAuto(on: auto, onChanged: onAuto!)),
            ],
            if (reveal != null) ...[const SizedBox(height: 12), reveal],
          ]),
        ),
      );
    }
    if (orders case final o?) return o;
    return ListView(children: [
      if (onAuto != null)
        RudraAuto(on: auto, onChanged: onAuto!),
      for (final (i, e) in b.enemies.indexed) _Enemy(number: i + 1, enemy: e, mantras: b.against(e), numbers: numbers, life: life, weakness: weakness),
      ?reveal,
      if (onNumbers != null && life)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('rudra_numbers'.tr, style: t.bodyLarge),
          value: numbers,
          onChanged: onNumbers,
        ),
    ]);
  }
}

/// A box to tick, with its name: touching either does.
class _Check extends StatelessWidget {
  const _Check(this.name, {required this.on, required this.onChanged});
  final String name;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Touchable(
        onTap: () => onChanged(!on),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ExcludeFocus(child: Checkbox(value: on, onChanged: (v) => onChanged(v ?? false))),
          Text(name, style: Theme.of(context).textTheme.bodyLarge),
        ]),
      );
}

/// The switch for the party to fight by itself.
class RudraAuto extends StatelessWidget {
  const RudraAuto({super.key, required this.on, required this.onChanged});
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('rudra_auto'.tr, style: Theme.of(context).textTheme.bodyLarge),
          value: on,
          onChanged: onChanged,
        ),
      );
}

class _Enemy extends StatelessWidget {
  const _Enemy({required this.number, required this.enemy, required this.mantras, required this.numbers, required this.life, required this.weakness});

  final int number;
  final RudraEnemy enemy;
  final List<RudraMantra> mantras;
  final bool numbers, life, weakness;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final weak = rudraElement(rudraWeakness(enemy.element));
    final name = enemy.name.isEmpty ? 'rudra_enemy'.trParams({'n': '$number'}) : enemy.name;
    return Opacity(
      opacity: enemy.hp == 0 ? 0.45 : 1,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: Snes.panel(color: Snes.surface),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(name, style: t.titleMedium)),
            Text('${'rudra_level'.tr} ${enemy.level}', style: t.titleSmall),
          ]),
          if (life) ...[
            const SizedBox(height: 6),
            RudraBar(label: 'rudra_hp'.tr, value: enemy.hp, max: enemy.hpMax, color: const Color(0xFFD8434A), numbers: numbers),
          ],
          if (weakness) const SizedBox(height: 8),
          if (!weakness)
            const SizedBox()
          else if (weak == null)
            Text('rudra_no_weakness'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted))
          else ...[
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('rudra_weak_to'.tr, style: t.bodyLarge),
              Icon(Icons.circle, size: 14, color: Color(weak.color)),
              Text(weak.nameKey.tr,
                  style: t.titleMedium?.copyWith(color: Snes.yellow)),
            ]),
            const SizedBox(height: 4),
            if (mantras.isEmpty)
              Text('rudra_no_mantra'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted))
            else
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final m in mantras.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: Snes.panel(),
                    child: Text(
                      '${m.label}'
                      '  ${m.cost} ${'rudra_mp'.tr}  · ${m.target}',
                      style: t.titleSmall,
                    ),
                  ),
              ]),
          ],
        ]),
      ),
    );
  }
}

/// Points left out of the most.
class RudraBar extends StatelessWidget {
  const RudraBar({super.key, required this.label, required this.value, required this.max, required this.color, this.numbers = true});

  /// Empty for the bar alone.
  final String label;
  final int? value;
  final int? max;
  final Color color;
  final bool numbers;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = value, m = max;
    return Row(children: [
      if (label.isNotEmpty) SizedBox(width: 34, child: Text(label, style: t.labelLarge)),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          // Seen going down with each blow.
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: v == null || m == null || m == 0 ? 0 : (v / m).clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOut,
            builder: (_, part, _) => LinearProgressIndicator(
              value: part,
              minHeight: 12,
              color: color,
              backgroundColor: Snes.light ? Snes.edge : const Color(0xFF05052E),
            ),
          ),
        ),
      ),
      if (numbers)
        SizedBox(
          width: 96,
          child: Text('${v ?? '?'} / ${m ?? '?'}',
              textAlign: TextAlign.end, style: t.titleSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
    ]);
  }
}
