import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_mantra_card.dart';
import 'rudra_mantras.dart';
import 'rudra_writer.dart';

/// Makes a mantra out of three pieces, and tells which of the list are not worth keeping after it.
class RudraMaker extends StatefulWidget {
  const RudraMaker({super.key, required this.channel, required this.mantras, required this.parts, this.onErase, this.onKeep});

  final MethodChannel channel;

  /// The list of the player.
  final List<RudraMantra> mantras;
  final RudraParts parts;

  /// Null while they cannot be done.
  final ValueChanged<RudraMantra>? onErase, onKeep;

  @override
  State<RudraMaker> createState() => _RudraMakerState();
}

class _RudraMakerState extends State<RudraMaker> {
  static const _most = 12;

  final _pieces = [_Piece('rudra_prefix'), _Piece('rudra_root'), _Piece('rudra_suffix')];
  bool _busy = false;
  (RudraWritten, String)? _answer;

  String get _word => _pieces.map((p) => p.letters).join();

  @override
  void dispose() {
    for (final p in _pieces) {
      p.own.dispose();
    }
    super.dispose();
  }

  Future<void> _write() async {
    final word = _word;
    if (word.isEmpty || word.length > _most || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _answer = null;
    });
    final answer = await RudraWritten.write(widget.channel, word);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _answer = (answer, word);
    });
  }

  void _change(VoidCallback how) => setState(() {
        how();
        _answer = null;
      });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final known = [widget.parts.prefixes, widget.parts.roots, widget.parts.suffixes];
    final word = _word, long = word.length > _most;
    return ListView(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, p) in _pieces.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _choice(p, known[i])),
        ],
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(word.isEmpty ? '—' : word,
                style: t.headlineSmall?.copyWith(color: long ? Snes.red : Snes.yellow, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(width: 10),
        RudraWriteButton(busy: _busy, onPressed: word.isEmpty || long ? null : _write),
      ]),
      if (long)
        Text('rudra_maker_long'.tr, style: t.bodyLarge?.copyWith(color: Snes.red))
      else
        for (final p in _pieces)
          if (rudraAffixes[p.letters] case final does?)
            Text('${p.letters}: ${does.tr}', style: t.bodyMedium?.copyWith(color: Snes.muted)),
      if (_answer case (final answer, final word)) ...[RudraAnswer(answer, word), ..._advice(answer, word)] else
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('rudra_maker_note'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        ),
    ]);
  }

  Widget _choice(_Piece p, List<String> known) {
    final t = Theme.of(context).textTheme;
    // What was chosen may have gone, with an older moment of the game.
    if (p.chosen.isNotEmpty && p.chosen != _Piece.write && !known.contains(p.chosen)) p.chosen = '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(p.name.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: Snes.panel(color: Snes.surface),
        child: DropdownButton<String>(
          value: p.chosen,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          dropdownColor: Snes.surfaceHigh,
          menuMaxHeight: 360,
          style: t.titleMedium,
          items: [
            DropdownMenuItem(value: '', child: Text('rudra_part_none'.tr, style: t.bodyLarge?.copyWith(color: Snes.muted))),
            DropdownMenuItem(
              value: _Piece.write,
              child: Text('rudra_part_own'.tr, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyLarge?.copyWith(color: Snes.lavender)),
            ),
            for (final s in known)
              DropdownMenuItem(
                value: s,
                child: Row(children: [
                  if (rudraTone(rudraRoots[s] ?? 0) case (_, final color)?) ...[
                    Icon(Icons.circle, size: 12, color: Color(color)),
                    const SizedBox(width: 8),
                  ],
                  Flexible(child: Text(s, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: _busy ? null : (s) => _change(() => p.chosen = s ?? ''),
        ),
      ),
      if (p.chosen == _Piece.write)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: RudraLetters(
              text: p.own, latin: true, hint: p.name, enabled: !_busy, autofocus: true, onChanged: (_) => _change(() {}), onDone: _write),
        ),
    ]);
  }

  /// Which of the list could go.
  List<Widget> _advice(RudraWritten answer, String word) {
    final all = widget.mantras;
    if (answer == RudraWritten.full) {
      final spare = [for (final m in all) if (all.any((o) => o.beats(m))) m];
      final weak = [...all]..sort((a, b) => a.power - b.power);
      return _offer('rudra_maker_room', word, spare.isEmpty ? weak.take(3) : spare);
    }
    if (answer != RudraWritten.done && answer != RudraWritten.already) return const [];
    final made = all.where((m) => m.name == word).firstOrNull;
    if (made == null) return const [];  // the list is about to come
    if (all.where((o) => o.beats(made)).firstOrNull case final better?) return _offer('rudra_maker_worse', better.label, [made]);
    final beaten = [for (final m in all) if (made.beats(m)) m];
    // Stronger, though it asks for more.
    final weaker = [for (final m in all) if (made.like(m) && made.power > m.power && !made.beats(m)) m];
    return [
      ..._offer('rudra_maker_beats', word, beaten),
      ..._offer('rudra_maker_stronger', word, weaker),
      if (beaten.isEmpty && weaker.isEmpty) RudraMantraLine(made, named: true, onErase: widget.onErase),
    ];
  }

  List<Widget> _offer(String why, String word, Iterable<RudraMantra> some) => [
        if (some.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(why.trParams({'n': word}), style: Theme.of(context).textTheme.bodyLarge),
          ),
        for (final m in some)
          Row(children: [
            Expanded(
              child: RudraMantraLine(m, named: true, onErase: widget.onErase, move: 'rudra_reserve_keep', onMove: widget.onKeep),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: widget.onErase == null ? null : () => RudraMantraCard.ask(context, m, widget.onErase),
              child: Text('rudra_erase'.tr),
            ),
          ]),
      ];
}

/// One of the three: nothing, one of those known, or what the player writes.
class _Piece {
  _Piece(this.name);
  static const write = '\u0000';

  final String name;
  final own = TextEditingController();
  String chosen = '';

  String get letters => chosen == write ? own.text : chosen;
}
