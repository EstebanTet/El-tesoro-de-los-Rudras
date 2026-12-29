import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../../ui/touchable.dart';
import 'rudra_bag.dart';
import 'rudra_battle.dart';
import 'rudra_bestiary.dart';
import 'rudra_cast.dart';
import 'rudra_journal.dart';
import 'rudra_mantras.dart';
import 'rudra_face.dart';
import 'rudra_gear.dart';
import 'rudra_mantra_card.dart';
import 'rudra_maker.dart';
import 'rudra_map.dart';
import 'rudra_music.dart';
import 'rudra_orders.dart';
import 'rudra_pad.dart';
import 'rudra_writer.dart';

/// Bottom-screen panel for Rudra no Hihou: what the game's own menu tells (party
/// and what it wears, things, mantras), the enemies and their weaknesses (shown
/// by itself when a battle starts) with its menu to touch, what has been said, the maps seen
/// so far and the soundtrack.
class RudraPanel extends StatefulWidget {
  const RudraPanel({
    super.key,
    required this.values,
    this.channel = const MethodChannel('com.sebappz.dsnes/emu'),
    this.pad,
  });

  final RudraPad? pad;

  final MethodChannel channel;

  final Map<String, int?> values;

  static const slots = 4;

  /// Slots in the party now. Empty before a game is loaded.
  static List<int> party(Map<String, int?> v) =>
      [for (var i = 0; i < slots; i++) if ((v['slot_flags.$i'] ?? 0) != 0 && _possible(v, i)) i];

  /// The console starts with noise in its memory: no character has those numbers.
  /// The same rule is in rudra_battle.cpp.
  static bool _possible(Map<String, int?> v, int i) {
    final level = v['level.$i'] ?? 1, max = v['hp_max.$i'] ?? 1;
    return level >= 1 && level <= 99 && max >= 1 && max <= 9999 && (v['hp.$i'] ?? 0) <= max;
  }

  @override
  State<RudraPanel> createState() => _RudraPanelState();
}

class _RudraPanelState extends State<RudraPanel> with SingleTickerProviderStateMixin {
  static const _battleTab = 3, _mapTab = 5;

  late final _tabs = TabController(length: 7, vsync: this);
  Timer? _timer;
  String _text = '';
  RudraBattle? _battle;
  RudraBag _bag = const RudraBag();
  RudraJournal _journal = const RudraJournal();
  RudraOrder? _order;
  bool _using = false;

  /// Whose things are being seen, instead of the party.
  int? _gear;

  /// That of the encyclopedia.
  var _page = _BookPage.mantras;
  var _mantraPage = _MantraPage.dictionary;

  /// Tab to go back to when the battle ends.
  int? _before;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 400), (_) => _refresh());
    _tabs.addListener(_tabChanged);
    widget.pad
      ?..turn = ((by) => _tabs.animateTo((_tabs.index + by) % _tabs.length))
      ..back = _back;
  }

  bool _back() {
    if (_tabs.index != 0 || !_bag.people.containsKey(_gear)) return false;
    setState(() => _gear = null);
    return true;
  }

  /// On the map a finger moves the map, not the tabs.
  bool _onMap = false;
  void _tabChanged() {
    final on = _tabs.index == _mapTab;
    if (on != _onMap) setState(() => _onMap = on);
  }

  @override
  void dispose() {
    widget.pad
      ?..turn = null
      ..back = null;
    _timer?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _use(RudraItem item) async {
    final people = _bag.people.entries.toList()..sort((a, b) => a.key - b.key);
    var slot = people.length == 1 ? people.single.key : null;
    slot ??= await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(title: Text('${item.name}: ${'rudra_use_on'.tr}'), children: [
        for (final p in people)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, p.key),
            child: Text('${p.value.name}   ${widget.values['hp.${p.key}'] ?? '?'} / ${widget.values['hp_max.${p.key}'] ?? '?'} ${'rudra_hp'.tr}'),
          ),
      ]),
    );
    if (slot != null) await _menu('useItem', {'id': item.id, 'slot': slot}, 'rudra_use_no');
  }

  /// The game's own menu does it, out of sight. `no` tells that it could not.
  Future<void> _menu(String what, Map<String, int> how, String no) async {
    if (!mounted || _using) return;
    setState(() => _using = true);
    var ok = false;
    try {
      ok = await widget.channel.invokeMethod<bool>(what, how) ?? false;
    } on PlatformException {
      // As if it could not be used.
    }
    if (!mounted) return;
    setState(() => _using = false);
    if (!ok) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(no.tr)));
    }
  }

  /// What there is to make mantras with.
  RudraParts get _parts => RudraParts(_journal.heard.keys, [for (final m in _bag.mantras) m.name, for (final m in _bag.reserve) m.name]);

  Future<void> _erase(RudraMantra m) => _menu('moveMantra', {'n': m.number - 1, 'how': 0}, 'rudra_erase_no');
  Future<void> _keep(RudraMantra m) => _menu('moveMantra', {'n': m.number - 1, 'how': 1}, 'rudra_reserve_no');
  Future<void> _bring(RudraMantra m) => _menu(
      'moveMantra', {'n': m.number - 1, 'how': 2}, _bag.mantras.length < 32 ? 'rudra_reserve_no' : 'rudra_reserve_full');
  Future<void> _drop(RudraMantra m) => _menu('moveMantra', {'n': m.number - 1, 'how': 3}, 'rudra_erase_no');

  /// Those of the other stories, to this one.
  Future<void> _bringOthers() => _menu('moveMantra', {'n': 0, 'how': 4}, 'rudra_reserve_no');

  /// A story has just begun without what was learned in the others: once for each.
  bool _asking = false;
  Future<void> _askOthers() async {
    if (_asking || _using || !_bag.asks || _battle != null) return;
    _asking = true;
    final keep = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => RudraKeepDialog(_bag.others));
    if (!mounted) return;
    if (keep == null) return;  // closed without an answer: again another day
    if (keep) {
      await _bringOthers();
    } else {
      await widget.channel.invokeMethod<bool>('moveMantra', {'n': 0, 'how': 5}).catchError((_) => false);
    }
    // What the game says now may still be from before.
    await Future<void>.delayed(const Duration(seconds: 2));
    _asking = false;
  }

  void _setAuto(bool on) => widget.channel.invokeMethod<void>('autoBattle', {'on': on}).catchError((_) {});

  Future<void> _refresh() async {
    try {
      final journal = RudraJournal.parse(
          await widget.channel.invokeMethod<String>('journal', {'version': _journal.version}), _journal);
      if (!mounted) return;
      if (journal != _journal) setState(() => _journal = journal);
      final text = await widget.channel.invokeMethod<String>('battle') ?? '';
      if (!mounted || text == _text) return;
      _text = text;
      final battle = RudraBattle.parse(text);
      if (battle != null && _battle == null && _tabs.index != _battleTab) {
        _before = _tabs.index;
        _tabs.animateTo(_battleTab);
      } else if (battle == null && _battle != null) {
        // Unless the player has gone to another one meanwhile.
        if (_before != null && _tabs.index == _battleTab) _tabs.animateTo(_before!);
        _before = null;
      }
      setState(() {
        _battle = battle;
        _bag = RudraBag.parse(text);
        _order = RudraOrder.parse(text);
      });
      _askOthers();
    } on MissingPluginException {
      _timer?.cancel();  // not in the built-in emulator's app (tests)
    } on PlatformException {
      // Asked again in a moment.
    }
  }

  @override
  Widget build(BuildContext context) {
    final idle = _battle == null && !_using;
    final canWrite = _battle == null && _bag.people.isNotEmpty && _bag.readable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(children: [
        LayoutBuilder(builder: (context, box) {
          final style = Theme.of(context).tabBarTheme.labelStyle ?? Theme.of(context).textTheme.titleSmall!;
          final names = [
            for (final k in const [
              'rudra_party', 'rudra_items', 'rudra_book', 'rudra_battle', 'rudra_said', 'rudra_map', 'rudra_music'
            ])
              k.tr
          ];
          // All of the same size: that of the longest.
          var widest = 1.0;
          for (final n in names) {
            final p = TextPainter(
                text: TextSpan(text: n, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))
              ..layout();
            widest = math.max(widest, p.width);
            p.dispose();
          }
          final fit = math.min(1.0, (box.maxWidth / names.length - 6) / widest);
          return TabBar(
            controller: _tabs,
            labelPadding: EdgeInsets.zero,
            tabs: [
              for (final n in names)
                Tab(child: Text(n, maxLines: 1, softWrap: false, overflow: TextOverflow.visible,
                    style: TextStyle(fontSize: (style.fontSize ?? 14) * fit))),
            ],
          );
        }),
        // The game takes a moment, out of sight.
        SizedBox(height: 10, child: _using ? const Center(child: LinearProgressIndicator(minHeight: 3)) : null),
        Expanded(
          child: TabBarView(controller: _tabs, physics: _onMap ? const NeverScrollableScrollPhysics() : null, children: [
            if (_bag.people.containsKey(_gear))
              RudraGearView(
                key: ValueKey(_gear), bag: _bag, slot: _gear!, values: widget.values,
                onCast: idle ? (m, on) => _menu('cast', {'a': m.number - 1, 'b': _gear!, 'c': on}, 'rudra_use_no') : null,
                onErase: idle ? _erase : null,
                onSlot: (s) => setState(() => _gear = s),
                onWear: idle ? (place, id) => _menu('wear', {'a': _gear!, 'b': place, 'c': id}, 'rudra_wear_no') : null,
              )
            else
              _Party(values: widget.values, bag: _bag, journal: _journal, onSaid: () => _tabs.animateTo(4),
                  onGear: _bag.readable ? (s) => setState(() => _gear = s) : null),
            RudraItems(bag: _bag, onUse: idle ? _use : null),
            _Book(
              page: _page,
              onPage: (page) => setState(() => _page = page),
              mantraPage: _mantraPage,
              onMantraPage: (page) => setState(() => _mantraPage = page),
              cast: RudraCast(people: _journal.people, channel: widget.channel),
              bestiary: RudraBestiary(beasts: _journal.beasts, channel: widget.channel, weakness: _bag.weakness),
              mantras: _Mantras(
              mantras: _bag.mantras,
              journal: _journal,
              parts: _parts,
              onErase: idle ? _erase : null,
              reserve: _bag.reserve,
              onKeep: idle && _bag.moreMantras ? _keep : null,
              onBring: idle ? _bring : null,
              onDrop: idle ? _drop : null,
              others: _bag.others,
              onOthers: idle ? _bringOthers : null,
              ),
              maker: !canWrite
                  ? Center(child: Text('rudra_write_not_now'.tr, textAlign: TextAlign.center))
                  : _bag.latin
                      ? RudraMaker(
                          channel: widget.channel,
                          mantras: _bag.mantras,
                          parts: _parts,
                          onErase: idle ? _erase : null,
                          onKeep: idle && _bag.moreMantras ? _keep : null,
                        )
                      : ListView(children: [RudraWriter(channel: widget.channel)]),
            ),
            RudraBattleView(
              battle: _battle,
              auto: _bag.auto,
              // Before a game is loaded there is no one to fight.
              onAuto: _battle != null || _bag.people.isNotEmpty ? _setAuto : null,
              orders: _order == null || _battle == null || _bag.auto
                  ? null
                  : RudraOrders(
                      cursor: widget.pad == null,
                      order: _order!, bag: _bag, battle: _battle!, channel: widget.channel, values: widget.values,
                      onAuto: _setAuto),
              life: _bag.life,
              onLife: (on) => widget.channel.invokeMethod<void>('enemyLife', {'on': on}).catchError((_) {}),
              weakness: _bag.weakness,
              onWeakness: (on) => widget.channel.invokeMethod<void>('enemyWeakness', {'on': on}).catchError((_) {}),
              numbers: _bag.numbers,
              onNumbers: (on) => widget.channel.invokeMethod<void>('enemyNumbers', {'on': on}).catchError((_) {}),
            ),
            RudraDialogues(journal: _journal, readable: _bag.latin),
            RudraMap(channel: widget.channel, pad: widget.pad, journal: _journal, look: _bag.people.values.firstOrNull?.look ?? -1),
            const RudraMusic(),
          ]),
        ),
      ]),
    );
  }
}

const _tabular = [ui.FontFeature.tabularFigures()];

String _n(int? v) => v == null ? '?' : '$v';

class _Party extends StatelessWidget {
  const _Party({required this.values, required this.bag, required this.journal, required this.onSaid, this.onGear});

  /// To see what someone wears and change it.
  final ValueChanged<int>? onGear;
  final RudraJournal journal;
  final VoidCallback onSaid;
  final RudraBag bag;
  final Map<String, int?> values;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final party = RudraPanel.party(values);
    if (party.isEmpty) {
      return Center(
        child: Text('rudra_no_party'.tr,
            textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    return ListView(children: [
      if (journal.place.isNotEmpty)
        Text(journal.place, style: t.titleMedium?.copyWith(color: Snes.lavender)),
      if (journal.said.isNotEmpty) ...[
        Text('rudra_last_said'.tr, style: t.titleSmall?.copyWith(color: Snes.lavender)),
        Touchable(onTap: onSaid, child: RudraWords(journal.said.last, lines: 3)),
        const SizedBox(height: 8),
      ],
      Row(children: [
        if (bag.days != null)
          Text('rudra_days'.trParams({'n': '${bag.days}'}),
              style: t.titleSmall?.copyWith(color: Snes.lavender, fontFeatures: _tabular)),
        Expanded(
          child: Text('${_n(values['money'])} Ragu',
              textAlign: TextAlign.end,
              style: t.titleLarge?.copyWith(color: Snes.yellow, fontFeatures: _tabular)),
        ),
      ]),
      for (final i in party) _Character(slot: i, onGear: onGear, values: values, person: bag.people[i], worn: [for (final w in bag.worn) if (w.slot == i) w]),
    ]);
  }
}

class _Character extends StatelessWidget {
  const _Character({required this.slot, required this.values, required this.worn, this.person, this.onGear});
  final ValueChanged<int>? onGear;
  final List<RudraWorn> worn;
  final RudraPerson? person;
  final int slot;
  final Map<String, int?> values;

  int? _v(String id) => values['$id.$slot'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = (person?.name ?? '').isEmpty ? 'rudra_character'.trParams({'n': '${slot + 1}'}) : person!.name;
    Widget numbers(List<String> ids) => Wrap(spacing: 14, runSpacing: 2, children: [
          for (final s in ids)
            Text('${'rudra_$s'.tr} ${_n(_v(s))}', style: t.bodyMedium?.copyWith(fontFeatures: _tabular)),
        ]);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: Snes.panel(color: Snes.surface),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (person case RudraPerson(:final look) when look >= 0) ...[
            InkWell(onTap: onGear == null ? null : () => onGear!(slot), child: RudraFace(look: look)),
            const SizedBox(width: 12),
          ],
          Expanded(child: Column(children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (person != null && person!.kind.isNotEmpty)
                TextSpan(text: '  ${person!.kind}', style: t.bodyMedium?.copyWith(color: Snes.lavender)),
            ]), style: t.titleMedium),
          ),
          Text('${'rudra_level'.tr} ${_n(_v('level'))}', style: t.titleMedium),
        ]),
        const SizedBox(height: 6),
        RudraBar(label: 'rudra_hp'.tr, value: _v('hp'), max: _v('hp_max'), color: const Color(0xFF3DBA6A)),
        const SizedBox(height: 4),
        RudraBar(label: 'rudra_mp'.tr, value: _v('mp'), max: _v('mp_max'), color: const Color(0xFF4C7EE8)),
          ])),
        ]),
        const SizedBox(height: 8),
        // The game works them out on opening its menu or in the first battle: until then they are 0.
        if (_v('strength') != 0) ...[
          numbers(const ['attack', 'defence', 'magic_defence']),
          const SizedBox(height: 2),
          numbers(const ['strength', 'agility', 'speed', 'spirit']),
        ],
        Text('rudra_next'.trParams({'n': _n(_v('to_next'))}),
            style: t.bodySmall?.copyWith(color: Snes.muted)),
        if (worn.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(children: [Expanded(child: Wrap(spacing: 16, runSpacing: 4, children: [
            for (final w in worn)
              Text.rich(TextSpan(children: [
                TextSpan(text: '${RudraWorn.places[w.place].tr}  ', style: TextStyle(color: Snes.lavender)),
                TextSpan(text: w.name),
              ]), style: t.bodyMedium),
          ])),
            if (onGear case final open?) OutlinedButton(onPressed: () => open(slot), child: Text('rudra_gear_open'.tr)),
          ]),
        ],
      ]),
    );
  }
}

enum _BookPage {
  mantras('rudra_mantras'),
  bestiary('rudra_beasts'),
  cast('rudra_cast');

  const _BookPage(this.label);
  final String label;
}

/// The two of the mantras.
enum _MantraPage {
  dictionary('rudra_dictionary', Icons.menu_book_rounded),
  maker('rudra_maker', Icons.build_rounded);

  const _MantraPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// The encyclopedia: the mantras and what makes them, the enemies and the people of the story.
class _Book extends StatelessWidget {
  const _Book({required this.page, required this.onPage, required this.mantraPage, required this.onMantraPage, required this.mantras, required this.maker, required this.bestiary, required this.cast});
  final _BookPage page;
  final ValueChanged<_BookPage> onPage;
  final _MantraPage mantraPage;
  final ValueChanged<_MantraPage> onMantraPage;
  final Widget mantras, maker, bestiary, cast;

  @override
  Widget build(BuildContext context) => Column(children: [
        SegmentedButton<_BookPage>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            backgroundColor: Snes.surface,
            selectedBackgroundColor: Snes.surfaceHigh,
            selectedForegroundColor: Snes.yellow,
            side: BorderSide(color: Snes.edge),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Snes.radius)),
          ),
          segments: [
            for (final p in _BookPage.values) ButtonSegment(value: p, label: Text(p.label.tr)),
          ],
          selected: {page},
          onSelectionChanged: (s) => onPage(s.first),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: switch (page) {
            _BookPage.mantras => Column(children: [
                Row(children: [
                  for (final p in _MantraPage.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: OutlinedButton.icon(
                          onPressed: () => onMantraPage(p),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: p == mantraPage ? Snes.surfaceHigh : Snes.surface,
                            foregroundColor: p == mantraPage ? Snes.yellow : Snes.text,
                            side: BorderSide(color: p == mantraPage ? Snes.yellow : Snes.edge, width: p == mantraPage ? 2 : 1),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Snes.radius)),
                          ),
                          icon: Icon(p.icon, size: 18),
                          label: Text(p.label.tr, textAlign: TextAlign.center),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 10),
                Expanded(child: mantraPage == _MantraPage.maker ? maker : mantras),
              ]),
            _BookPage.bestiary => bestiary,
            _BookPage.cast => cast,
          },
        ),
      ]);
}

class _Mantras extends StatelessWidget {
  const _Mantras({required this.mantras, required this.journal, required this.parts, this.onErase, this.reserve = const [],
      this.onKeep, this.onBring, this.onDrop, this.others = 0, this.onOthers});

  /// How many there are in the other stories, and to bring them.
  final int others;
  final VoidCallback? onOthers;

  /// Null while they cannot be done.
  final ValueChanged<RudraMantra>? onErase, onKeep, onBring, onDrop;

  /// Those that do not fit in the list.
  final List<RudraMantra> reserve;

  final RudraParts parts;
  final RudraJournal journal;
  final List<RudraMantra> mantras;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final own = {for (final m in mantras) m.name};
    final heard = [for (final word in journal.heard.keys) if (!rudraAffixes.containsKey(word) && !own.contains(word)) word];
    final affixes = [
      for (final word in rudraAffixes.keys) if (journal.heard.containsKey(word) || parts.suffixes.contains(word)) word,
    ];
    Widget words(List<String> all) => Wrap(spacing: 8, runSpacing: 6, children: [
          for (final word in all)
            OutlinedButton(
              onPressed: () => showDialog<void>(context: context, builder: (_) => RudraHeardCard(word, journal.heard[word] ?? const [])),
              child: Text(word, style: t.titleMedium),
            ),
        ]);
    Widget heading(String key) => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(key.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
        );
    return ListView(children: [
      if (mantras.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('rudra_mantras_touch'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        ),
      for (final (tone, some) in rudraByTone(mantras, worth: true)) ...[
        RudraToneHeading(tone),
        for (final m in some) RudraMantraLine(m, onErase: onErase, move: 'rudra_reserve_keep', onMove: onKeep),
      ],
      if (reserve.isNotEmpty) ...[
        heading('rudra_reserve'),
        for (final (_, some) in rudraByTone(reserve, worth: true))
          for (final m in some) RudraMantraLine(m, named: true, onErase: onDrop, move: 'rudra_reserve_bring', onMove: onBring),
      ],
      if (others > 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onOthers,
              icon: const Icon(Icons.group_outlined, size: 18),
              label: Text('rudra_others_bring'.trParams({'n': '$others'})),
            ),
          ),
        ),
      if (heard.isNotEmpty) ...[heading('rudra_mantras_heard'), words(heard)],
      if (affixes.isNotEmpty) ...[heading('rudra_affixes'), words(affixes)],
      heading('rudra_opposites'),
      for (final (a, b) in rudraOpposites)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Expanded(child: _Element(a, known: !a.hidden || parts.roots.contains(a.root))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.swap_horiz_rounded, color: Snes.muted),
            ),
            Expanded(child: _Element(b, known: !b.hidden || parts.roots.contains(b.root))),
          ]),
        ),
      heading('rudra_tones'),
      Wrap(spacing: 18, runSpacing: 6, children: [
        for (final tone in rudraOtherTones)
          if (rudraTone(tone) case (final name, final color)?)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 14, color: Color(color)),
              const SizedBox(width: 6),
              Text(name.tr, style: t.bodyMedium),
            ]),
      ]),
      const SizedBox(height: 10),
      Text('rudra_latin_note'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
    ]);
  }
}

class _Element extends StatelessWidget {
  const _Element(this.element, {required this.known});
  final bool known;
  final RudraElement element;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: Snes.panel(color: Snes.surface),
      child: Row(children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: Color(element.color), shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(known ? element.root : '???', style: t.titleMedium),
        const SizedBox(width: 8),
        Expanded(
          child: Text(element.nameKey.tr,
              textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
        ),
      ]),
    );
  }
}

/// When another story begins: whether to keep the mantras learned in those before.
class RudraKeepDialog extends StatelessWidget {
  const RudraKeepDialog(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('rudra_keep_title'.tr),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('rudra_keep_ask'.tr),
            const SizedBox(height: 10),
            Text('rudra_keep_note'.trParams({'n': '$count'}),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Snes.muted)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('rudra_keep_no'.tr)),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(context, true), child: Text('rudra_keep_yes'.tr)),
        ],
      );
}
