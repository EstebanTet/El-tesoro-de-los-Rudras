import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../../ui/touchable.dart';
import 'rudra_bag.dart';
import 'rudra_battle.dart';
import 'rudra_face.dart';
import 'rudra_figure.dart';
import 'rudra_mantra_card.dart';
import 'rudra_mantras.dart';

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

/// The battle's menu, to touch: a big button for each thing, over the whole tab.
class RudraOrders extends StatelessWidget {
  const RudraOrders({
    super.key,
    required this.order,
    required this.bag,
    required this.battle,
    required this.channel,
    this.values = const {},
    this.onAuto,
    this.cursor = true,
  });

  /// Shows where the game has its own; not with a gamepad in the panel, which has another.
  final bool cursor;

  final RudraOrder order;
  final RudraBag bag;
  final RudraBattle battle;
  final MethodChannel channel;

  /// The panel's, for the party's life.
  final Map<String, int?> values;

  /// Lets the party fight by itself.
  final ValueChanged<bool>? onAuto;

  static const _attack = Color(0xFFC8343C), _mantra = Color(0xFF5A4FD6), _item = Color(0xFFC07A14), _defend = Color(0xFF2B8F55);
  static const _plain = Color(0xFF4A5A86), _foe = Color(0xFF8C2A3C), _friend = Color(0xFF23704A);

  void _hand(int phase, [int row = 0, int page = 0]) =>
      channel.invokeMethod<void>('hand', {'phase': phase, 'row': row, 'page': page}).catchError((_) {});

  /// The game shows its lists four by four.
  void _nth(int phase, int i) => _hand(phase, i % 4, i ~/ 4);

  String _name(RudraEnemy e) => e.name.isEmpty ? 'rudra_enemy'.trParams({'n': '${e.place + 1}'}) : e.name;

  /// In the game's own words; with the Japanese one, only its element.
  String _does(RudraMantra m) =>
      [m.about.isEmpty ? rudraElement(m.element)?.nameKey.tr ?? '' : m.about.replaceFirst(RegExp(r'\.\s*$'), ''), m.target]
          .where((s) => s.isNotEmpty)
          .join(' · ');

  /// The enemies standing it does more harm to, each name once.
  String _strong(RudraMantra m) {
    if (!bag.weakness) return '';
    final names = {for (final e in battle.enemies) if (e.hp > 0 && m.element & rudraWeakness(e.element) != 0) _name(e)};
    return names.isEmpty ? '' : 'rudra_strong'.trParams({'n': names.join(', ')});
  }

  String _weakness(RudraEnemy e) {
    if (!bag.weakness) return '';
    final weak = rudraElement(rudraWeakness(e.element));
    return weak == null ? '' : '${'rudra_weak_to'.tr} ${weak.nameKey.tr}';
  }

  /// The colour of what it is about, dark enough for white letters.
  static Color _dye(int tone) {
    final c = rudraTone(tone)?.$2;
    return c == null ? _plain : Color.lerp(Color(c), const Color(0xFF14102C), c == 0xFFF1F0F5 ? .5 : .32)!;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final people = bag.people.keys.toList()..sort();
    final slot = order.who < people.length ? people[order.who] : null;
    final person = bag.people[slot];
    final names = {for (final i in bag.items) i.id: i};
    final things = bag.order.entries.where((e) => names.containsKey(e.value)).toList()
      ..sort((a, b) => a.key - b.key);
    final mp = values['mp.$slot'];
    final place = order.row + order.page * 4;
    Widget life(int slot) => RudraBar(
        label: '', value: values['hp.$slot'], max: values['hp_max.$slot'], color: const Color(0xFF3DBA6A));

    final kinds = order.phase == RudraOrder.mantras ? rudraByTone(bag.mantras) : const <(int, List<RudraMantra>)>[];
    final buttons = switch (order.phase) {
      RudraOrder.orders => [
          for (final (i, (k, icon, color)) in const [
            ('rudra_do_attack', null, _attack),
            ('rudra_do_mantra', Icons.auto_awesome_rounded, _mantra),
            ('rudra_do_item', Icons.backpack_rounded, _item),
            ('rudra_do_defend', Icons.shield_rounded, _defend),
          ].indexed)
            _Choice(k.tr,
                icon: icon == null
                    ? const CustomPaint(size: Size.square(38), painter: _Sword())
                    : Icon(icon, size: 38, color: Colors.white),
                color: color, on: cursor && order.row == i, onTap: () => _hand(order.phase, i)),
        ],
      RudraOrder.mantras => [
          for (final m in kinds.expand((kind) => kind.$2))
            _Choice(m.label, detail: '${m.cost} ${'rudra_mp'.tr}', color: _dye(m.tone),
                about: _does(m), extra: _strong(m), stars: m.halves, weak: mp != null && mp < m.cost,
                on: cursor && place == m.number - 1, onTap: () => _nth(order.phase, m.number - 1)),
        ],
      RudraOrder.things => [
          for (final e in things)
            _Choice(names[e.value]!.name, detail: '×${names[e.value]!.count + names[e.value]!.extra}',
                color: _dye(names[e.value]!.tone),
                about: names[e.value]!.about,
                on: cursor && place == e.key, onTap: () => _nth(order.phase, e.key)),
        ],
      _ => [
          for (final e in battle.enemies)
            if (e.hp > 0)
              _Choice(_name(e), color: _foe, about: _weakness(e),
                  face: e.art == 0 ? null : RudraFigure(number: e.art, channel: channel),
                  bar: bag.life
                      ? RudraBar(label: '', value: e.hp, max: e.hpMax, color: const Color(0xFFFF5A5F), numbers: bag.numbers)
                      : null,
                  on: cursor && order.page == 1 && order.row == e.place, onTap: () => _hand(order.phase, e.place, 1)),
          for (final (i, s) in people.indexed)
            _Choice(bag.people[s]!.name, color: _friend,
                face: bag.people[s]!.look < 0
                    ? null
                    : (battle.party[s] ?? 0) == 0
                        ? RudraFace(look: bag.people[s]!.look, width: 48)
                        : RudraFigure(number: battle.party[s]!, channel: channel),
                bar: values['hp_max.$s'] == null ? null : life(s),
                on: cursor && order.page == 0 && order.row == i, onTap: () => _hand(order.phase, i)),
        ],
    };

    final who = Row(children: [
        if (person != null && person.look >= 0) ...[
          RudraFace(look: person.look, width: 52),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(person?.name ?? '', style: t.titleMedium?.copyWith(color: Snes.yellow)),
            if (values['hp_max.$slot'] != null) ...[
              const SizedBox(height: 5),
              RudraBar(label: 'rudra_hp'.tr, value: values['hp.$slot'], max: values['hp_max.$slot'], color: const Color(0xFF3DBA6A)),
              if (values['mp_max.$slot'] != null) ...[
                const SizedBox(height: 3),
                RudraBar(label: 'rudra_mp'.tr, value: mp, max: values['mp_max.$slot'], color: const Color(0xFF4C7EE8)),
              ],
            ],
          ]),
        ),
      ]);
    final foes = [
      for (final e in battle.enemies)
        if (e.hp > 0)
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_name(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
            const SizedBox(height: 2),
            RudraBar(label: '', value: e.hp, max: e.hpMax, color: const Color(0xFFD8434A), numbers: false),
          ]),
    ];
    final grid = LayoutBuilder(builder: (context, box) {
          // On a narrow screen a life bar does not fit in half of it.
          final each = order.phase == RudraOrder.target && box.maxWidth < 480 ? 1 : 2;
          // The mantras go by kinds, each from a new row; the rest, all together.
          final parts = <(int?, List<Widget>)>[];
          var from = 0;
          for (final (tone, some) in kinds) {
            parts.add((tone, buttons.sublist(from, from += some.length)));
          }
          if (kinds.isEmpty) parts.add((null, buttons));
          final rows = parts.fold(0, (n, part) => n + (part.$2.length + each - 1) ~/ each);
          // As tall as there is room for: few choices, big buttons.
          final tall = rows == 0 ? 0.0 : ((box.maxHeight - (rows - 1) * 8) / rows).clamp(76.0, 170.0);
          return SingleChildScrollView(
            child: Column(children: [
              for (final (tone, buttons) in parts) ...[
              if (tone != null) RudraToneHeading(tone),
              for (var i = 0; i < buttons.length; i += each)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: tall),
                    child: IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: buttons[i]),
                        if (each == 2) ...[
                          const SizedBox(width: 8),
                          Expanded(child: i + 1 < buttons.length ? buttons[i + 1] : const SizedBox()),
                        ],
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          );
        });
    final foot = order.phase == RudraOrder.orders
        ? onAuto == null
            ? const SizedBox()
            : RudraAuto(on: bag.auto, onChanged: onAuto!)
        : SizedBox(
          height: 48,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF3A4A9C),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _hand(0),
            icon: const Icon(Icons.undo_rounded),
            label: Text('rudra_do_back'.tr),
          ),
        );
    final showFoes = bag.life && order.phase != RudraOrder.target && foes.isNotEmpty;

    return LayoutBuilder(builder: (context, box) {
      // A phone lying down: what there is to know at the left, the buttons at the right.
      if (box.maxHeight < 380 && box.maxWidth > 560 && box.maxWidth > box.maxHeight * 1.8) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: box.maxWidth * .34,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    who,
                    if (showFoes)
                      for (final f in foes) Padding(padding: const EdgeInsets.only(top: 8), child: f),
                  ]),
                ),
              ),
              const SizedBox(height: 6),
              foot,
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(child: grid),
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        who,
        if (showFoes) ...[
          const SizedBox(height: 8),
          Row(children: [
            for (final (i, f) in foes.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: f)],
          ]),
        ],
        const SizedBox(height: 10),
        Expanded(child: grid),
        const SizedBox(height: 8),
        foot,
      ]);
    });
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.label, {
    required this.color,
    this.icon,
    this.face,
    this.detail,
    this.about = '',
    this.extra = '',
    this.stars = 0,
    this.bar,
    this.weak = false,
    required this.on,
    required this.onTap,
  });

  static const _notice = Color(0xFFFFE27A);

  final String label;
  final Color color;

  /// Of whom it is on.
  final Widget? face;
  final Widget? icon;
  final String? detail;

  /// What it does, small, under its name.
  final String about;

  /// How strong it is, in halves; 0 when that is not known.
  final int stars;

  /// Something to notice.
  final String extra;

  /// Its life.
  final Widget? bar;

  /// It cannot be paid for.
  final bool weak;

  /// The game's cursor is on it.
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white);
    final dye = weak ? Color.lerp(color, const Color(0xFF44424E), .75)! : color;
    return Touchable(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? Snes.yellow : Color.lerp(dye, Colors.white, .35)!, width: 3),
          // Two tones with a clean cut, like a pixel drawing.
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .5, .5, 1],
            colors: [
              Color.lerp(dye, Colors.white, .12)!, Color.lerp(dye, Colors.white, .12)!, dye, dye,
            ],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: icon != null
            ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                icon!,
                const SizedBox(width: 14),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: t.headlineSmall))),
              ])
            : Row(children: [
                if (face case final f?) ...[f, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(child: Text(label, style: t.titleLarge)),
                        if (detail case final d?)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(20)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (stars > 0) ...[RudraStars(stars, size: 16), const SizedBox(width: 8)],
                              Text(d, style: t.titleSmall),
                            ]),
                          ),
                      ]),
                      if (bar case final b?) ...[const SizedBox(height: 6), DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: b)],
                      if (about.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(about, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                      ],
                      if (extra.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(children: [
                          const Icon(Icons.bolt_rounded, size: 18, color: _notice),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(extra, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: t.bodyMedium?.copyWith(color: _notice, fontWeight: FontWeight.w700)),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ]),
      ),
    );
  }
}

/// The attack's sign, dot by dot.
class _Sword extends CustomPainter {
  const _Sword();

  static const _dots = [
    '.........###',
    '........####',
    '.......####.',
    '......####..',
    '.....####...',
    '#...####....',
    '##.####.....',
    '.#####......',
    '..###.......',
    '.#####......',
    '###..##.....',
    '##..........',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final dot = size.width / _dots.length, paint = Paint()..color = Colors.white;
    for (final (y, row) in _dots.indexed) {
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '#') canvas.drawRect(Rect.fromLTWH(x * dot, y * dot, dot + .3, dot + .3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Sword old) => false;
}
