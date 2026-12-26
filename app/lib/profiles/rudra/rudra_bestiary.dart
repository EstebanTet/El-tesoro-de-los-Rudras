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

/// Names in groups, and what is known of the one touched.
class RudraIndex extends StatefulWidget {
  const RudraIndex({super.key, required this.groups, required this.hint, required this.about});

  final List<(String, List<String>)> groups;

  /// What to say before any is touched.
  final String hint;
  final List<Widget> Function(String name) about;

  @override
  State<RudraIndex> createState() => _RudraIndexState();
}

class _RudraIndexState extends State<RudraIndex> {
  String? _chosen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 4,
        child: ListView(children: [
          for (final (title, names) in widget.groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Text('$title · ${names.length}', style: t.titleSmall?.copyWith(color: Snes.lavender)),
            ),
            for (final name in names)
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
        child: widget.groups.any((g) => g.$2.contains(_chosen))
            ? ListView(key: ValueKey(_chosen), children: widget.about(_chosen!))
            : Center(
                child: Text(widget.hint, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted))),
      ),
    ]);
  }
}

/// The card of the one touched.
class RudraCard extends StatelessWidget {
  const RudraCard({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(14),
        decoration: Snes.panel(color: Snes.surface),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Snes.yellow)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
}

class RudraFact extends StatelessWidget {
  const RudraFact(this.name, this.value, {super.key, this.color});
  final String name, value;
  final int? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name.tr, style: t.bodyMedium?.copyWith(color: Snes.lavender)),
        Row(children: [
          if (color case final c?) ...[Icon(Icons.circle, size: 14, color: Color(c)), const SizedBox(width: 6)],
          Expanded(child: Text(value, style: t.titleMedium)),
        ]),
      ]),
    );
  }
}

/// The enemies met: their names by type, and what is known of the one touched.
class RudraBestiary extends StatelessWidget {
  const RudraBestiary({super.key, required this.beasts, required this.channel, required this.weakness});

  final List<RudraBeast> beasts;
  final MethodChannel channel;

  /// Whether the player wants to be told what they are weak to.
  final bool weakness;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (beasts.isEmpty) {
      return Center(
        child: Text('rudra_beasts_none'.tr, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    // Some have the same name and another form: they go together.
    final byName = <String, List<RudraBeast>>{};
    for (final b in beasts) {
      byName.putIfAbsent(b.label, () => []).add(b);
    }
    final groups = <String, List<String>>{};
    for (final MapEntry(key: name, value: forms) in byName.entries) {
      groups.putIfAbsent(forms.first.typeNames.firstOrNull ?? 'rudra_type_none', () => []).add(name);
    }
    return RudraIndex(
      groups: [
        for (final type in [for (final (_, name) in RudraBeast.types) name, 'rudra_type_none'])
          if (groups[type] case final names?)
            (type.tr, names..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))),
      ],
      hint: 'rudra_beasts_touch'.tr,
      about: (name) => [for (final b in byName[name]!) _card(context, b)],
    );
  }

  Widget _card(BuildContext context, RudraBeast b) {
    final t = Theme.of(context).textTheme;
    final weak = rudraElement(rudraWeakness(b.element)), own = rudraElement(b.element);
    Widget remark(String key) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(key.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        );
    return RudraCard(title: b.label, children: [
      if (b.drawn) Center(child: RudraFigure(key: ValueKey(b.kind), number: -1 - b.kind, channel: channel, width: 128)),
      if (b.typeNames.isNotEmpty) RudraFact('rudra_beast_type', b.typeNames.map((n) => n.tr).join(', ')),
      if (!weakness)
        remark('rudra_beast_hidden')
      else if (weak == null || own == null)
        remark('rudra_no_weakness')
      else ...[
        RudraFact('rudra_weak_to', weak.nameKey.tr, color: weak.color),
        RudraFact('rudra_resists', own.nameKey.tr, color: own.color),
      ],
      if (b.place.isNotEmpty) RudraFact('rudra_beast_place', b.place),
    ]);
  }
}
