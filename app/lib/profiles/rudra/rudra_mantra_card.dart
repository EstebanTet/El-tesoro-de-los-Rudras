import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_bag.dart';
import 'rudra_mantras.dart';

/// Five stars, filled by halves.
class RudraStars extends StatelessWidget {
  const RudraStars(this.halves, {super.key, this.size = 18});

  /// From 0 to 10.
  final int halves;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${halves / 2} / 5',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(
              halves >= i * 2 ? Icons.star_rounded : halves == i * 2 - 1 ? Icons.star_half_rounded : Icons.star_outline_rounded,
              size: size,
              color: halves >= i * 2 - 1 ? Snes.yellow : Snes.muted,
            ),
        ]),
      );
}

/// Over those of the same kind in a list.
class RudraToneHeading extends StatelessWidget {
  const RudraToneHeading(this.tone, {super.key});
  final int tone;

  @override
  Widget build(BuildContext context) {
    final (name, color) = rudraTone(tone) ?? ('rudra_other', 0xFF8C93A6);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(children: [
        Icon(Icons.circle, size: 14, color: Color(color)),
        const SizedBox(width: 8),
        Text(name.tr, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Snes.lavender)),
      ]),
    );
  }
}

/// All that is known of a mantra, with what to delete it.
class RudraMantraCard extends StatelessWidget {
  const RudraMantraCard(this.mantra, {super.key, this.canErase = false, this.move});

  final RudraMantra mantra;
  final bool canErase;

  /// Name (a key) of what takes it to the reserve or out of it; null when it cannot be done.
  final String? move;

  /// `onErase` once the player is sure; null for those that are not in the list now.
  static Future<void> open(BuildContext context, RudraMantra mantra,
      {ValueChanged<RudraMantra>? onErase, String? move, ValueChanged<RudraMantra>? onMove}) async {
    final erase = await showDialog<bool>(
        context: context,
        builder: (_) => RudraMantraCard(mantra, canErase: onErase != null, move: onMove == null ? null : move));
    if (erase == false) onMove?.call(mantra);
    if (erase != true || !context.mounted) return;
    await ask(context, mantra, onErase);
  }

  /// `onErase` if the player is sure.
  static Future<void> ask(BuildContext context, RudraMantra mantra, ValueChanged<RudraMantra>? onErase) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('rudra_erase_ask'.trParams({'n': mantra.label})),
        content: Text('rudra_erase_note'.tr),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('cancel'.tr)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text('rudra_erase'.tr)),
        ],
      ),
    );
    if (sure == true) onErase?.call(mantra);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = mantra;
    final tone = rudraTone(m.tone);
    Widget line(String name, Widget what) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            SizedBox(width: 130, child: Text(name, style: t.bodyLarge?.copyWith(color: Snes.lavender))),
            Expanded(child: Align(alignment: Alignment.centerLeft, child: what)),
          ]),
        );
    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text(m.label)),
        Text('${m.cost} ${'rudra_mp'.tr}', style: t.titleMedium?.copyWith(color: Snes.yellow)),
      ]),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (m.about.isNotEmpty) Text(m.about, style: t.bodyLarge),
            if (m.halves > 0)
              line('rudra_effect_${m.effect}'.tr, RudraStars(m.halves, size: 28))
            else
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('rudra_effect_none'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
              ),
            if (tone case (final name, final color)?)
              line(
                'rudra_mantra_kind'.tr,
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 14, color: Color(color)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(name.tr, style: t.bodyLarge)),
                ]),
              ),
            line('rudra_mantra_whom'.tr, Text(m.target, style: t.bodyLarge)),
            line('rudra_mantra_when'.tr, Text((m.castable ? 'rudra_mantra_always' : 'rudra_spells_fight').tr, style: t.bodyLarge)),
          ]),
        ),
      ),
      actions: [
        if (canErase) TextButton(onPressed: () => Navigator.pop(context, true), child: Text('rudra_erase'.tr)),
        if (move != null) TextButton(onPressed: () => Navigator.pop(context, false), child: Text(move!.tr)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text('rudra_recap_close'.tr)),
      ],
    );
  }
}

/// One of a list. Touching it tells more.
class RudraMantraLine extends StatelessWidget {
  const RudraMantraLine(this.mantra, {super.key, this.named = false, this.onErase, this.move, this.onMove});
  final ValueChanged<RudraMantra>? onErase, onMove;
  final String? move;

  /// Says its kind: where no heading does.
  final bool named;
  final RudraMantra mantra;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tone = named ? rudraTone(mantra.tone) : null;
    return InkWell(
      onTap: () => RudraMantraCard.open(context, mantra, onErase: onErase, move: move, onMove: onMove),
      child: RudraLine(
      tone: mantra.tone,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(mantra.label, style: t.titleMedium),
              if (tone case (final name, final color)?) ...[
                const SizedBox(width: 12),
                Icon(Icons.circle, size: 12, color: Color(color)),
                const SizedBox(width: 6),
                Flexible(child: Text(name.tr, overflow: TextOverflow.ellipsis, style: t.bodyMedium)),
              ],
            ]),
            Text([if (mantra.about.isNotEmpty) mantra.about, mantra.target].join(' · '),
                style: t.bodyMedium?.copyWith(color: Snes.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${mantra.cost} ${'rudra_mp'.tr}', style: t.titleMedium?.copyWith(color: Snes.yellow)),
          if (mantra.halves > 0) RudraStars(mantra.halves),
        ]),
      ]),
      ),
    );
  }
}

/// What the game has said of a mantra, or of what is added to them.
class RudraHeardCard extends StatelessWidget {
  const RudraHeardCard(this.word, this.said, {super.key});

  final String word;
  final List<String> said;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final does = rudraAffixes[word];
    return AlertDialog(
      title: Text(word),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (does != null) Text(does.tr, style: t.bodyLarge),
            if (said.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: does == null ? 0 : 14, bottom: 4),
                child: Text('rudra_heard_said'.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
              ),
            for (final s in said)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: t.bodyMedium)),
            if (does == null && said.isEmpty) Text('rudra_heard_before'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('rudra_recap_close'.tr))],
    );
  }
}
