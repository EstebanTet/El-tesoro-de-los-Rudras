import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_bag.dart';
import 'rudra_battle.dart';
import 'rudra_face.dart';
import 'rudra_mantra_card.dart';

/// The page of a character: half of it with what they wear, place by place, and what is in the bag for each;
/// the other half with the mantras. The game's own menu does the rest (menu_hands.h).
class RudraGearView extends StatefulWidget {
  const RudraGearView({super.key, required this.bag, required this.slot, required this.onSlot, required this.values, this.onWear, this.onCast, this.onErase});

  /// To delete a mantra. Null while it cannot be done.
  final ValueChanged<RudraMantra>? onErase;

  final Map<String, int?> values;
  final void Function(RudraMantra, int on)? onCast;

  final RudraBag bag;
  final int slot;

  /// To see another character; null, to go back.
  final ValueChanged<int?> onSlot;

  /// Place and thing, 0 to take off. Null while it cannot be done.
  final void Function(int place, int id)? onWear;

  static const sums = ['attack', 'strength', 'agility', 'speed', 'spirit', 'defence', 'magic_defence'];

  @override
  State<RudraGearView> createState() => _RudraGearViewState();
}

class _RudraGearViewState extends State<RudraGearView> {
  int _open = 0;

  /// Those that change from [from] to [to]: better in green, worse in red.
  Widget _changes(List<int> from, List<int> to, {bool gain = false}) {
    final t = Theme.of(context).textTheme;
    final parts = [
      for (final (i, name) in RudraGearView.sums.indexed)
        if (from.length > i && to.length > i && from[i] != to[i])
          Text(
            '${'rudra_$name'.tr} ${gain ? '${to[i] > from[i] ? '+' : ''}${to[i] - from[i]}' : '${from[i]} → ${to[i]}'}',
            style: t.bodyMedium?.copyWith(
                color: to[i] > from[i] ? Snes.green : const Color(0xFFFF7B7F),
                fontFeatures: const [FontFeature.tabularFigures()]),
          ),
    ];
    if (parts.isEmpty) return Text('rudra_gear_same'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted));
    return Wrap(spacing: 14, runSpacing: 2, children: parts);
  }

  Widget _piece(String name, String about, Widget numbers, Widget? button, {int tone = 0, int count = 0}) {
    final t = Theme.of(context).textTheme;
    return RudraLine(
      tone: tone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: name),
              if (count > 1) TextSpan(text: '  ×$count', style: TextStyle(color: Snes.yellow)),
            ]), style: t.titleMedium),
            if (about.isNotEmpty) Text(about, style: t.bodyMedium?.copyWith(color: Snes.muted)),
            const SizedBox(height: 2),
            numbers,
            if (button != null) Align(alignment: Alignment.centerRight, child: button),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bag = widget.bag, slot = widget.slot, wear = widget.onWear;
    final now = bag.sums[slot] ?? const <int>[];
    final person = bag.people[slot];
    final worn = {for (final w in bag.worn) if (w.slot == slot) w.place: w};
    final things = {for (final i in bag.items) i.id: i};
    final gear = [for (final g in bag.gear) if (g.slot == slot) g];

    List<Widget> inside(int place) {
      final on = worn[place];
      final without = gear.where((g) => g.place == place && g.id == 0).firstOrNull;
      // The best first, by what the place is for.
      int worth(RudraGear g) => place == 0 ? g.after[0] : g.after[5] + g.after[6];
      final others = [for (final g in gear) if (g.place == place && g.id != 0 && things.containsKey(g.id)) g]
        ..sort((a, b) => worth(b) - worth(a));
      return [
        if (on != null)
          _piece(on.name, on.about, without == null ? const SizedBox() : _changes(without.after, now, gain: true),
              // The game lets no one without a weapon.
              place == 0 ? null : OutlinedButton(onPressed: wear == null ? null : () => wear(place, 0), child: Text('rudra_take_off'.tr))),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text((others.isEmpty ? 'rudra_gear_none' : 'rudra_gear_can').tr, style: t.bodyMedium?.copyWith(color: Snes.lavender)),
        ),
        for (final g in others)
          if (things[g.id] case final i?)
            _piece(i.name, [i.about, if (g.hands) 'rudra_gear_hands'.tr].where((s) => s.isNotEmpty).join('\n'),
                _changes(now, g.after),
                i.id == on?.id
                    ? null
                    : OutlinedButton(
                        onPressed: wear == null || g.hands ? null : () => wear(place, g.id), child: Text('rudra_wear'.tr)),
                tone: i.tone, count: i.count + i.extra),
        const SizedBox(height: 10),
      ];
    }

    final head = <Widget>[
      Row(children: [
        IconButton(
            onPressed: () => widget.onSlot(null), icon: const Icon(Icons.arrow_back_rounded), tooltip: 'rudra_party'.tr),
        for (final p in bag.people.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Opacity(
              opacity: p.key == slot ? 1 : 0.45,
              child: InkWell(onTap: () => widget.onSlot(p.key), child: RudraFace(look: p.value.look, width: 48)),
            ),
          ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(person?.name ?? '', overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(color: Snes.yellow)),
            Wrap(spacing: 14, runSpacing: 2, children: [
              for (final (i, name) in RudraGearView.sums.indexed)
                if (now.length > i)
                  Text('${'rudra_$name'.tr} ${now[i]}', style: t.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ]),
        ),
      ]),
    ];
    final gearHalf = ListView(children: [
      for (final (place, name) in RudraWorn.places.indexed) ...[
        const SizedBox(height: 6),
        Material(
          color: place == _open ? Snes.surfaceHigh : Snes.surface,
          shape: RoundedRectangleBorder(
              side: BorderSide(color: place == _open ? Snes.gold : Snes.edge), borderRadius: BorderRadius.circular(Snes.radius)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _open = place == _open ? -1 : place),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name.tr, style: t.bodyMedium?.copyWith(color: Snes.lavender)),
                    Text(worn[place]?.name ?? '—', style: t.titleMedium),
                  ]),
                ),
                Icon(place == _open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Snes.muted),
              ]),
            ),
          ),
        ),
        if (place == _open) ...inside(place),
      ],
    ]);
    Widget half(String title, Widget inside) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: t.titleMedium?.copyWith(color: Snes.lavender)),
            Expanded(child: inside),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...head,
      const SizedBox(height: 8),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          half('rudra_equipment'.tr, gearHalf),
          const SizedBox(width: 14),
          half('${'rudra_mantras'.tr} · ${widget.values['mp.$slot'] ?? '?'} ${'rudra_mp'.tr}',
              RudraSpells(bag: bag, slot: slot, values: widget.values, onCast: widget.onCast, onErase: widget.onErase)),
        ]),
      ),
    ]);
  }
}

/// The mantras as said by one character: those that work out of a battle, to touch, and the rest.
class RudraSpells extends StatelessWidget {
  const RudraSpells({super.key, required this.bag, required this.slot, required this.values, this.onCast, this.onErase});

  /// Null while it cannot be done.
  final ValueChanged<RudraMantra>? onErase;

  final RudraBag bag;
  final int slot;
  final Map<String, int?> values;

  /// The mantra and who gets it. Null while it cannot be done.
  final void Function(RudraMantra, int on)? onCast;

  /// For one, it is asked for whom.
  Future<void> _ask(BuildContext context, RudraMantra m) async {
    final people = bag.people.entries.toList()..sort((a, b) => a.key - b.key);
    final on = m.all || people.length == 1
        ? slot
        : await showDialog<int>(
            context: context,
            builder: (context) => SimpleDialog(title: Text('${m.label}: ${'rudra_cast_on'.tr}'), children: [
              for (final p in people)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, p.key),
                  child: Row(children: [
                    if (p.value.look >= 0) ...[RudraFace(look: p.value.look, width: 44), const SizedBox(width: 12)],
                    Expanded(child: Text(p.value.name)),
                    Text('${values['hp.${p.key}'] ?? '?'} / ${values['hp_max.${p.key}'] ?? '?'} ${'rudra_hp'.tr}'),
                  ]),
                ),
            ]),
          );
    if (on != null) onCast?.call(m, on);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final points = values['mp.$slot'] ?? 0;
    final stands = (values['hp.$slot'] ?? 0) > 0;
    Widget row(RudraMantra m) {
      final can = m.castable && stands && points >= m.cost;
      return InkWell(
        onTap: can && onCast != null ? () => _ask(context, m) : null,
        child: RudraLine(
          tone: m.tone,
          child: Row(children: [
            Expanded(
              child: Opacity(
                opacity: can ? 1 : 0.5,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(m.label, style: t.titleMedium)),
                    Text('${m.cost} ${'rudra_mp'.tr}', style: t.titleMedium?.copyWith(color: Snes.yellow)),
                  ]),
                  Text([if (m.about.isNotEmpty) m.about, m.target].join(' · '), style: t.bodyMedium?.copyWith(color: Snes.muted)),
                  if (m.halves > 0) RudraStars(m.halves),
                ]),
              ),
            ),
            IconButton(
              onPressed: () => RudraMantraCard.open(context, m, onErase: onErase),
              icon: Icon(Icons.info_outline_rounded, color: Snes.lavender),
              tooltip: 'rudra_mantra_more'.tr,
            ),
          ]),
        ),
      );
    }

    Widget heading(String key) => Padding(
        padding: const EdgeInsets.only(top: 8), child: Text(key.tr, style: t.bodyMedium?.copyWith(color: Snes.lavender)));
    final all = [for (final (_, some) in rudraByTone(bag.mantras)) ...some];
    final now = [for (final m in all) if (m.castable) m], fight = [for (final m in all) if (!m.castable) m];
    return ListView(children: [
      if (bag.mantras.isEmpty) heading('rudra_spells_none'),
      if (now.isNotEmpty) heading('rudra_spells_now'),
      for (final m in now) row(m),
      if (fight.isNotEmpty) heading('rudra_spells_fight'),
      for (final m in fight) row(m),
    ]);
  }
}
