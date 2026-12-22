import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_bag.dart';
import 'rudra_battle.dart';

/// What the battle is asking for (battle_hands.h). The cursor is the game's: buttons and
/// touch can be mixed.
class RudraOrder {
  const RudraOrder(this.phase, this.who, this.row, this.page);

  static const orders = 1, mantras = 2, things = 3, target = 5;
  final int phase, who, row, page;

  static RudraOrder? parse(String? text) {
    for (final line in (text ?? '').split('\n')) {
      final f = line.split('\t');
      if (f[0] != 'k' || f.length != 5) continue;
      final n = [for (final v in f.skip(1)) int.tryParse(v) ?? 0];
      return RudraOrder(n[0], n[1], n[2], n[3]);
    }
    return null;
  }
}

/// The battle's menu, to touch.
class RudraOrders extends StatelessWidget {
  const RudraOrders({super.key, required this.order, required this.bag, required this.battle, required this.channel});

  final RudraOrder order;
  final RudraBag bag;
  final RudraBattle battle;
  final MethodChannel channel;

  void _hand(int phase, [int row = 0, int page = 0]) =>
      channel.invokeMethod<void>('hand', {'phase': phase, 'row': row, 'page': page}).catchError((_) {});

  /// The game shows its lists four by four.
  void _nth(int phase, int i) => _hand(phase, i % 4, i ~/ 4);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final people = bag.people.keys.toList()..sort();
    final who = order.who < people.length ? bag.people[people[order.who]]?.name ?? '' : '';
    final names = {for (final i in bag.items) i.id: i};
    final things = bag.order.entries.where((e) => names.containsKey(e.value)).toList()
      ..sort((a, b) => a.key - b.key);
    final buttons = switch (order.phase) {
      RudraOrder.orders => [
          for (final (i, k) in const ['rudra_do_attack', 'rudra_do_mantra', 'rudra_do_item', 'rudra_do_defend'].indexed)
            _Choice(k.tr, on: order.row == i, onTap: () => _hand(order.phase, i)),
        ],
      RudraOrder.mantras => [
          for (final m in bag.mantras)
            _Choice(m.label, detail: '${m.cost} ${'rudra_mp'.tr}', color: rudraElement(m.element)?.color,
                on: order.row + order.page * 4 == m.number - 1, onTap: () => _nth(order.phase, m.number - 1)),
        ],
      RudraOrder.things => [
          for (final e in things)
            _Choice(names[e.value]!.name, detail: '×${names[e.value]!.count + names[e.value]!.extra}',
                on: order.row + order.page * 4 == e.key, onTap: () => _nth(order.phase, e.key)),
        ],
      _ => [
          for (final e in battle.enemies)
            if (e.hp > 0)
              _Choice(e.name.isEmpty ? 'rudra_enemy'.trParams({'n': '${e.place + 1}'}) : e.name,
                  detail: '${e.hp}', color: 0xFFD8434A,
                  on: order.page == 1 && order.row == e.place, onTap: () => _hand(order.phase, e.place, 1)),
          for (final (i, slot) in people.indexed)
            _Choice(bag.people[slot]!.name, color: 0xFF3DBA6A,
                on: order.page == 0 && order.row == i, onTap: () => _hand(order.phase, i)),
        ],
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: Snes.panel(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: Text(who, style: t.titleMedium?.copyWith(color: Snes.yellow))),
          if (order.phase != RudraOrder.orders)
            TextButton.icon(
              onPressed: () => _hand(0),
              icon: const Icon(Icons.undo_rounded),
              label: Text('rudra_do_back'.tr),
            ),
        ]),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(child: Wrap(spacing: 8, runSpacing: 8, children: buttons)),
        ),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.label, {this.detail, this.color, required this.on, required this.onTap});

  final String label;
  final String? detail;
  final int? color;

  /// The game's cursor is on it.
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: Snes.panel(color: on ? Snes.edge : Snes.surface),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (color case final c?) ...[Icon(Icons.circle, size: 12, color: Color(c)), const SizedBox(width: 8)],
          Flexible(child: Text(label, style: t.titleMedium)),
          if (detail case final d?) ...[
            const SizedBox(width: 10),
            Text(d, style: t.titleSmall?.copyWith(color: Snes.yellow)),
          ],
        ]),
      ),
    );
  }
}
