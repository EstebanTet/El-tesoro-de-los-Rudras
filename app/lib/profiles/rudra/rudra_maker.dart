import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_mantra_card.dart';
import 'rudra_mantras.dart';
import 'rudra_own_parts.dart';
import 'rudra_writer.dart';

/// Makes a mantra out of three pieces, or written whole, and puts it side by side with those of its kind.
class RudraMaker extends StatefulWidget {
  const RudraMaker({super.key, required this.channel, required this.mantras, required this.parts, this.onErase, this.onKeep, this.own});

  final MethodChannel channel;

  /// The list of the player.
  final List<RudraMantra> mantras;
  final RudraParts parts;

  /// Null while they cannot be done.
  final ValueChanged<RudraMantra>? onErase, onKeep;

  /// The pieces the player has kept; those of the app if null.
  final RudraOwnParts? own;

  @override
  State<RudraMaker> createState() => _RudraMakerState();
}

class _RudraMakerState extends State<RudraMaker> {
  static const _most = 12;

  final _pieces = [_Piece('rudra_prefix'), _Piece('rudra_root'), _Piece('rudra_suffix')];
  bool _busy = false;
  (RudraWritten, String)? _answer;

  /// Name of the one it is compared with, when the player chooses it.
  String? _against;

  late final _own = widget.own ?? RudraOwnParts();

  /// The mantra: what the pieces make, or what the player writes in its place.
  final _whole = TextEditingController();
  String get _word => _whole.text;

  /// The root of the one written.
  String _root = '';

  @override
  void initState() {
    super.initState();
    _own.load().then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});  // without those kept
  }

  @override
  void dispose() {
    for (final p in _pieces) {
      p.own.dispose();
      p.focus.dispose();
    }
    _whole.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    final word = _word;
    if (word.isEmpty || word.length > _most || _busy) return;
    _pieces.where((p) => p.chosen == _Piece.write).forEach(_keep);
    final root = _pieces[1].letters;
    _root = root.isNotEmpty ? root : RudraParts(const [], [word]).roots.firstOrNull ?? '';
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
        _whole.text = _pieces.map((p) => p.letters).join();
        _answer = _against = null;
      });

  /// Keeps what is written in a piece, and chooses it.
  void _keep(_Piece p) {
    final s = p.own.text;
    if (s.isEmpty) return;
    _change(() {
      _own.add(_pieces.indexOf(p), s);  // also if it is known here: another game may not know it
      p.chosen = s;
      p.own.clear();
    });
    p.focus.requestFocus();  // a gamepad goes on from there
  }

  List<String> _found(_Piece p) => [widget.parts.prefixes, widget.parts.roots, widget.parts.suffixes][_pieces.indexOf(p)];
  List<String> _known(_Piece p) => {..._found(p), ..._own.all[_pieces.indexOf(p)]}.toList();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final word = _word, long = word.length > _most;
    return ListView(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, p) in _pieces.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _choice(p, _known(p))),
        ],
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: RudraLetters(
            text: _whole,
            latin: true,
            hint: 'rudra_maker_whole',
            enabled: !_busy,
            style: t.titleLarge?.copyWith(color: long ? Snes.red : Snes.yellow, fontWeight: FontWeight.w700),
            // Written by hand, it is no longer what the pieces make.
            onChanged: (_) => setState(() {
              for (final p in _pieces) {
                p.chosen = '';
                p.own.clear();
              }
              _answer = _against = null;
            }),
            onDone: _write,
          ),
        ),
        const SizedBox(width: 10),
        RudraWriteButton(busy: _busy, label: 'rudra_maker_create', onPressed: word.isEmpty || long ? null : _write),
      ]),
      if (long)
        Text('rudra_maker_long'.tr, style: t.bodyLarge?.copyWith(color: Snes.red)),
      if (_answer case (final answer, final word)) ...[RudraAnswer(answer, word), ..._advice(answer, word)] else
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('rudra_maker_note'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        ),
    ]);
  }

  /// What a piece does, in a few words; empty when it is not known.
  String _does(_Piece p, String s) {
    final at = _pieces.indexOf(p);
    if (at == 1) {
      final tone = rudraRoots[s] ?? widget.mantras.where((m) => m.name == s).firstOrNull?.tone ?? 0;
      return rudraTone(tone)?.$1.tr.toLowerCase() ?? '';
    }
    final kind = rudraRoots[_pieces[1].letters], cures = kind == 64;
    if (kind == 128) return '';  // those of earth have sums of their own
    if (rudraTurns[s] case final turned? when !cures || turned == 3) return 'rudra_effect_$turned'.tr.toLowerCase();
    if (at == 0) {
      if (rudraPairs[s] case (final end, final power)?) {
        return cures ? 'rudra_piece_with'.trParams({'s': end}) : '${'rudra_piece_with'.trParams({'s': end})}: ${_adds(power, true)}';
      }
    }
    if (at == 2 && s == 'REX' && kind == 4) return _adds(28, false);  // the only one out of line
    if ((at == 0 ? rudraPrefixes : rudraSuffixes)[s] case (final harm, final all, final cure, final allCure)?) {
      if (harm == -10) return 'rudra_piece_none'.tr;  // all that the root has
      return _adds(cures ? cure : harm, cures ? allCure : all);
    }
    if ((at == 0 ? {...rudraUneven.$1, ...rudraFickle.$1} : {...rudraUneven.$2, ...rudraFickle.$2}).contains(s)) return 'rudra_piece_fickle'.tr;
    // One the player made up: from a mantra that has it and nothing else.
    for (final m in widget.mantras) {
      for (final MapEntry(key: root, value: tone) in rudraRoots.entries) {
        if (tone == 128 || (tone == 64) != cures || m.name != (at == 0 ? '$s$root' : '$root$s')) continue;
        if (m.tone != tone) return m.effect == 0 ? '' : 'rudra_effect_${m.effect}'.tr.toLowerCase();
        return _adds(m.power - (cures ? 20 : 10), m.all);
      }
    }
    return '';
  }

  static String _adds(int power, bool all) => [
        if (power != 0 || !all) 'rudra_piece_force'.trParams({'n': power < 0 ? '−${-power}' : '+$power'}),
        if (all) 'rudra_piece_all'.tr,
      ].join(', ');

  Widget _choice(_Piece p, List<String> known) {
    final t = Theme.of(context).textTheme;
    // What was chosen may have gone, with an older moment of the game.
    if (p.chosen.isNotEmpty && p.chosen != _Piece.write && !known.contains(p.chosen)) p.chosen = '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(p.name.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
      const SizedBox(height: 4),
      Container(
        decoration: Snes.panel(color: Snes.surface),
        child: DropdownButton<String>(
          value: p.chosen,
          focusNode: p.focus,
          isExpanded: true,
          itemHeight: null,
          padding: const EdgeInsets.symmetric(horizontal: 10),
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
                  Flexible(
                    child: Text.rich(
                      TextSpan(text: s, children: [
                        if (_does(p, s) case final does when does.isNotEmpty)
                          TextSpan(text: ' ($does)', style: t.bodyMedium?.copyWith(color: Snes.muted)),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
          ],
          onChanged: _busy ? null : (s) => _change(() => p.chosen = s ?? ''),
        ),
      ),
      if (p.chosen == _Piece.write)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Expanded(
              child: RudraLetters(
                  text: p.own, latin: true, hint: p.name, enabled: !_busy, autofocus: true, onChanged: (_) => _change(() {}), onDone: () => _keep(p)),
            ),
            const SizedBox(width: 6),
            OutlinedButton(onPressed: _busy || p.own.text.isEmpty ? null : () => _keep(p), child: Text('rudra_part_keep'.tr)),
          ]),
        ),
      if (_own.all[_pieces.indexOf(p)].contains(p.chosen))
        TextButton(
          onPressed: _busy
              ? null
              : () => _change(() {
                    _own.remove(_pieces.indexOf(p), p.chosen);
                    if (!_found(p).contains(p.chosen)) p.chosen = '';
                    p.focus.requestFocus();
                  }),
          child: Text('rudra_part_drop'.trParams({'n': p.chosen}), textAlign: TextAlign.center),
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
    if (made == null) return const [];  // the list is about to come, or it has been deleted
    // With what is added, the game may make something else of the root.
    final root = _root;
    final was = rudraTone(rudraRoots[root] ?? all.where((m) => m.name == root).firstOrNull?.tone ?? 0), now = rudraTone(made.tone);
    final turned = was == null || now == null || was == now
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('rudra_maker_turned'.trParams({'n': word, 'r': root, 'a': was.$1.tr.toLowerCase(), 'b': now.$1.tr.toLowerCase()}),
                style: Theme.of(context).textTheme.bodyLarge),
          );
    // Those that do the same, the most alike first.
    int far(RudraMantra m) => (made.like(m) ? 0 : 1000) + (made.power - m.power).abs();
    final others = [for (final m in all) if (m.number != made.number && made.sameAs(m)) m]
      ..sort((a, b) => far(a) - far(b));
    if (others.isEmpty) return [?turned, const SizedBox(height: 6), RudraMantraLine(made, named: true, onErase: widget.onErase)];
    final other = others.where((m) => m.name == _against).firstOrNull ?? others.first;
    return [
      ?turned,
      const SizedBox(height: 6),
      if (others.length > 1)
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('rudra_maker_against'.tr, style: Theme.of(context).textTheme.bodyLarge),
          for (final m in others)
            ChoiceChip(
              label: Text(m.label, style: TextStyle(color: m.number == other.number ? Snes.yellow : Snes.text)),
              selectedColor: Snes.surfaceHigh,
              showCheckmark: false,
              selected: m.number == other.number,
              onSelected: (_) => setState(() => _against = m.name),
            ),
        ]),
      const SizedBox(height: 8),
      RudraVersus(made, other, onErase: widget.onErase),
    ];
  }

  List<Widget> _offer(String why, String word, Iterable<RudraMantra> some) => [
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

/// Two mantras side by side. In each line the best of the two is marked.
class RudraVersus extends StatelessWidget {
  const RudraVersus(this.a, this.b, {super.key, this.onErase});
  final RudraMantra a, b;
  final ValueChanged<RudraMantra>? onErase;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    TableRow line(String name, Widget Function(RudraMantra m, bool best) cell, [int Function(RudraMantra m)? worth]) {
      final more = worth == null ? 0 : worth(a).compareTo(worth(b));
      return TableRow(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: Snes.edge.withValues(alpha: 0.4)))),
        children: [
          for (final w in [
            Text(name, style: t.bodyLarge?.copyWith(color: Snes.lavender)),
            cell(a, more > 0),
            cell(b, more < 0),
          ])
            Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7), child: w),
        ],
      );
    }

    Text words(String s, bool best) =>
        Text(s, style: t.bodyLarge?.copyWith(color: best ? Snes.green : null, fontWeight: best ? FontWeight.w700 : null));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: Snes.panel(color: Snes.surface),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(0.7)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [
            const SizedBox.shrink(),
            for (final m in [a, b])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(m.label, style: t.titleMedium?.copyWith(color: Snes.yellow))),
              ),
          ]),
          if (rudraTone(a.tone) case (final name, final color)?)
            line(
              'rudra_mantra_kind'.tr,
              (_, _) => Row(children: [
                Icon(Icons.circle, size: 12, color: Color(color)),
                const SizedBox(width: 6),
                Flexible(child: words(name.tr, false)),
              ]),
            ),
          if (a.halves > 0 || b.halves > 0)
            line(
              'rudra_effect_${a.effect}'.tr,
              (m, best) => Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                words('${m.power}', best),
                RudraStars(m.halves),
              ]),
              (m) => m.power,
            ),
          line('rudra_maker_cost'.tr, (m, best) => words('${m.cost} ${'rudra_mp'.tr}', best), (m) => -m.cost),
          line('rudra_mantra_whom'.tr, (m, best) => words(m.target, best), (m) => m.all ? 1 : 0),
          if (a.castable != b.castable)
            line('rudra_mantra_when'.tr, (m, best) => words((m.castable ? 'rudra_mantra_always' : 'rudra_spells_fight').tr, best),
                (m) => m.castable ? 1 : 0),
          line(
            '',
            (m, _) => Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: onErase == null ? null : () => RudraMantraCard.ask(context, m, onErase),
                child: Text('rudra_erase'.tr),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the three: nothing, one of those known, or what the player writes.
class _Piece {
  _Piece(this.name);
  static const write = '\u0000';

  final String name;
  final own = TextEditingController();
  final focus = FocusNode();
  String chosen = '';

  String get letters => chosen == write ? own.text : chosen;
}
