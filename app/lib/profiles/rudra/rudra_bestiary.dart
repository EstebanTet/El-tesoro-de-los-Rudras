import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_figure.dart';

/// A kind of enemy already met (bestiary.h). The game has no description of any.
class RudraBeast {
  const RudraBeast(this.kind, this.name, this.element, this.type, this.drawn, this.place);
  final int kind, element, type;
  final String name;

  /// Whether there is a drawing of it.
  final bool drawn;

  /// Where it was first met; empty when it is not known.
  final String place;

  String get label => name.isEmpty ? 'rudra_enemy'.trParams({'n': '${kind + 1}'}) : name;

  /// The marks of the game's own table, those that some weapons look for. One with several goes with the first.
  static const types = [
    (0x000040, 'rudra_type_undead'),
    (0x400000, 'rudra_type_giant'),
    (0x001000, 'rudra_type_water'),
    (0x000800, 'rudra_type_reptile'),
    (0x000010, 'rudra_type_beast'),
    (0x000008, 'rudra_type_flying'),
    (0x800000, 'rudra_type_spirit'),
    (0x000002, 'rudra_type_plant'),
    (0x000020, 'rudra_type_machine'),
    (0x000100, 'rudra_type_human'),
  ];

  List<String> get typeNames => [for (final (bit, name) in types) if (type & bit != 0) name];
}

/// The enemies met: their names by type, and what is known of the one touched.
class RudraBestiary extends StatefulWidget {
  const RudraBestiary({super.key, required this.beasts, required this.channel, required this.weakness});

  final List<RudraBeast> beasts;
  final MethodChannel channel;

  /// Whether the player wants to be told what they are weak to.
  final bool weakness;

  @override
  State<RudraBestiary> createState() => _RudraBestiaryState();
}

class _RudraBestiaryState extends State<RudraBestiary> {
  String? _chosen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (widget.beasts.isEmpty) {
      return Center(
        child: Text('rudra_beasts_none'.tr, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    // Some have the same name and another form: they go together.
    final byName = <String, List<RudraBeast>>{};
    for (final b in widget.beasts) {
      byName.putIfAbsent(b.label, () => []).add(b);
    }
    final groups = <String, List<String>>{};
    for (final MapEntry(key: name, value: forms) in byName.entries) {
      groups.putIfAbsent(forms.first.typeNames.firstOrNull ?? 'rudra_type_none', () => []).add(name);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 4,
        child: ListView(children: [
          for (final type in [for (final (_, name) in RudraBeast.types) name, 'rudra_type_none'])
            if (groups[type] case final names?) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 2),
                child: Text('${type.tr} · ${names.length}', style: t.titleSmall?.copyWith(color: Snes.lavender)),
              ),
              for (final name in names..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Material(
                    color: name == _chosen ? Snes.surfaceHigh : Snes.surface,
                    shape: RoundedRectangleBorder(
                        side: BorderSide(color: name == _chosen ? Snes.gold : Snes.edge),
                        borderRadius: BorderRadius.circular(Snes.radius)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _chosen = name),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleMedium),
                      ),
                    ),
                  ),
                ),
            ],
          const SizedBox(height: 8),
        ]),
      ),
      const SizedBox(width: 14),
      Expanded(
        flex: 5,
        child: switch (byName[_chosen]) {
          final forms? => ListView(key: ValueKey(_chosen), children: [for (final b in forms) _card(b)]),
          _ => Center(
              child: Text('rudra_beasts_touch'.tr,
                  textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted))),
        },
      ),
    ]);
  }

  Widget _card(RudraBeast b) {
    final t = Theme.of(context).textTheme;
    final weak = rudraElement(rudraWeakness(b.element)), own = rudraElement(b.element);
    Widget line(String key, String value, [int? color]) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(key.tr, style: t.bodyMedium?.copyWith(color: Snes.lavender)),
            Row(children: [
              if (color != null) ...[Icon(Icons.circle, size: 14, color: Color(color)), const SizedBox(width: 6)],
              Expanded(child: Text(value, style: t.titleMedium)),
            ]),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: Snes.panel(color: Snes.surface),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(b.label, style: t.titleLarge?.copyWith(color: Snes.yellow)),
        const SizedBox(height: 8),
        if (b.drawn) Center(child: RudraFigure(key: ValueKey(b.kind), number: -1 - b.kind, channel: widget.channel, width: 128)),
        if (b.typeNames.isNotEmpty) line('rudra_beast_type', b.typeNames.map((n) => n.tr).join(', ')),
        if (!widget.weakness)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('rudra_beast_hidden'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
          )
        else if (weak == null || own == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('rudra_no_weakness'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
          )
        else ...[
          line('rudra_weak_to', weak.nameKey.tr, weak.color),
          line('rudra_resists', own.nameKey.tr, own.color),
        ],
        if (b.place.isNotEmpty) line('rudra_beast_place', b.place),
      ]),
    );
  }
}
