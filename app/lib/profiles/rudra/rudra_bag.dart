import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_mantras.dart';

class RudraItem {
  const RudraItem(this.id, this.count, this.name, this.about, [this.extra = 0, this.tone = 0]);

  /// The game's number: weapons first, then what is worn, then what is used.
  final int id;
  final int count;

  /// More of them, in the reserve (reserve.h).
  final int extra;
  final String name, about;

  /// What it is about: see [rudraTone].
  final int tone;

  static const firstUsed = 232;
  bool get used => id >= firstUsed;
}

class RudraWorn {
  const RudraWorn(this.slot, this.place, this.name, this.about, [this.id = 0]);

  /// Character, and which of [places] it is.
  final int slot, place;
  final String name, about;

  /// As in [RudraItem].
  final int id;

  static const places = ['rudra_weapon', 'rudra_shield', 'rudra_armour', 'rudra_helmet', 'rudra_other'];
}

/// A thing of the bag that a character can wear.
class RudraGear {
  const RudraGear(this.slot, this.place, this.id, this.hands, this.after);

  /// Thing 0 is none: how one would be without what is worn there.
  final int slot, place, id;

  /// It cannot be worn with what is in the other hand.
  final bool hands;

  /// The numbers of the game's menu with it, in the order of `RudraGearView.sums`.
  final List<int> after;
}

class RudraPerson {
  const RudraPerson(this.name, this.kind, [this.look = -1]);

  /// Empty when this version's letters are not known.
  final String name, kind;

  /// Whose face the game draws: goes with the class (faces.h).
  final int look;
}

/// What the game's menu tells, from the emulator (rudra_battle.cpp).
class RudraBag {
  const RudraBag({this.items = const [], this.worn = const [], this.gear = const [], this.sums = const {}, this.mantras = const [], this.reserve = const [], this.moreMantras = false, this.others = 0, this.asks = false, this.people = const {}, this.days, this.readable = true, this.order = const {}, this.auto = false, this.numbers = true, this.life = true, this.weakness = true});

  final List<RudraItem> items;
  final List<RudraWorn> worn;
  final List<RudraGear> gear;

  /// The same numbers now, by character.
  final Map<int, List<int>> sums;
  final List<RudraMantra> mantras;

  /// Those that do not fit in the list, and whether they can be put aside.
  final List<RudraMantra> reserve;
  final bool moreMantras;

  /// By the character's place, from 0.
  final Map<int, RudraPerson> people;

  /// Things by the place they have in the game's list, from 0.
  final Map<int, int> order;

  /// The party fights by itself.
  final bool auto;

  /// The enemies' life in figures too, not only their bars.
  final bool numbers;

  /// Whether the life of the enemies is shown: the game never tells it.
  final bool life;

  /// Whether what they are weak to is told: nor does the game.
  final bool weakness;

  /// How many mantras of the other stories of this saved game are not in this one, and whether it has just begun
  /// and the player has not said yet what to do with them.
  final int others;
  final bool asks;

  /// False with the Japanese game: its dialogues cannot be read.
  bool get latin => people.isEmpty || people.values.every((p) => !p.kind.contains(RegExp('[ぁ-ヿ一-龯]')));

  /// Days that have passed in the game. Null before a game is loaded.
  final int? days;

  /// False when this version of the game has names that cannot be read.
  final bool readable;

  static RudraBag parse(String? text) {
    final items = <RudraItem>[];
    final worn = <RudraWorn>[];
    final gear = <RudraGear>[];
    final sums = <int, List<int>>{};
    final people = <int, RudraPerson>{};
    final extra = <int, int>{};
    final order = <int, int>{};
    int? days;
    var others = 0;
    var asks = false, readable = true, auto = false, numbers = true, life = true, weakness = true, more = false;
    for (final line in (text ?? '').split('\n')) {
      final f = line.split('\t');
      int n(int i) => int.tryParse(f[i]) ?? 0;
      if (f[0] == 'x') readable = false;
      if (f[0] == 'a') auto = true;
      if (f[0] == 'n') numbers = false;
      if (f[0] == 'v') life = false;
      if (f[0] == 'l') more = true;
      if (f[0] == 'w') weakness = false;
      if (f[0] == 'k' && f.length == 3) (others, asks) = (n(1), f[2] == '1');
      if (f[0] == 'r' && f.length == 3) extra[n(1)] = n(2);
      if (f[0] == 'b' && f.length == 3) order[n(1)] = n(2);
      if (f[0] == 'd' && f.length == 2) days = int.tryParse(f[1]);
      if (f[0] == 'c' && f.length == 5) people[n(1)] = RudraPerson(f[2], f[3], n(4));
      if (f[0] == 'o' && f.length >= 5) items.add(RudraItem(n(1), n(2), f[3], f[4], 0, f.length > 5 ? n(5) : 0));
      if (f[0] == 's' && f.length == 9) sums[n(1)] = [for (var i = 2; i < 9; i++) n(i)];
      if (f[0] == 'g' && f.length == 12) gear.add(RudraGear(n(1), n(2), n(3), f[4] == '1', [for (var i = 5; i < 12; i++) n(i)]));
      if (f[0] == 'q' && f.length >= 5 && n(2) < RudraWorn.places.length) worn.add(RudraWorn(n(1), n(2), f[3], f[4], f.length > 5 ? n(5) : 0));
    }
    return RudraBag(
        items: [for (final i in items) RudraItem(i.id, i.count, i.name, i.about, extra[i.id] ?? 0, i.tone)],
        order: order, auto: auto, numbers: numbers, life: life, weakness: weakness, worn: worn, gear: gear, sums: sums, mantras: RudraMantra.parse(text), reserve: RudraMantra.parse(text, 'z'), moreMantras: more, others: others, asks: asks, people: people, days: days, readable: readable);
  }
}

/// What is carried, with what each thing does: things to use first.
class RudraItems extends StatelessWidget {
  const RudraItems({super.key, required this.bag, this.onUse});

  /// Asks to use one; null when it cannot be done.
  final ValueChanged<RudraItem>? onUse;

  final RudraBag bag;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (bag.items.isEmpty) {
      return Center(
        child: Text((bag.readable ? 'rudra_items_none' : 'rudra_items_unreadable').tr,
            textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    final gear = bag.items.where((i) => !i.used);
    return ListView(children: [
      for (final i in bag.items.where((i) => i.used)) _Item(i, onUse: onUse),
      if (gear.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text('rudra_gear'.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
        ),
      for (final i in gear) _Item(i),
    ]);
  }
}

/// A line of a list, with the colour of what it is about at its side.
class RudraLine extends StatelessWidget {
  const RudraLine({super.key, required this.tone, required this.child});
  final int tone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = rudraTone(tone)?.$2;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      clipBehavior: Clip.antiAlias,
      decoration: Snes.panel(color: Snes.surface),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(width: 6, color: color == null ? Colors.transparent : Color(color))),
        ),
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 8, 12, 8), child: child),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.item, {this.onUse});
  final RudraItem item;
  final ValueChanged<RudraItem>? onUse;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return RudraLine(
      tone: item.tone,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: t.titleMedium),
            if (item.about.isNotEmpty) Text(item.about, style: t.bodyMedium?.copyWith(color: Snes.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        if (onUse case final use?) ...[
          OutlinedButton(onPressed: () => use(item), child: Text('rudra_use'.tr)),
          const SizedBox(width: 12),
        ],
        Text('×${item.count + item.extra}',
            style: t.titleLarge?.copyWith(
                color: Snes.yellow, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}
