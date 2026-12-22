import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../game_profile.dart';
import 'rudra_mantras.dart';
import 'rudra_map.dart';
import 'rudra_music.dart';

/// Bottom-screen panel for Rudra no Hihou: the party, the map seen so far, a
/// mantra guide to have at hand while writing spells, and the soundtrack.
class RudraPanel extends StatelessWidget {
  const RudraPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const slots = 4;

  /// Slots in the party now. Empty before a game is loaded.
  static List<int> party(Map<String, int?> v) {
    return [for (var i = 0; i < slots; i++) if ((v['slot_flags.$i'] ?? 0) != 0) i];
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(children: [
          TabBar(tabs: [Tab(text: 'rudra_party'.tr), Tab(text: 'rudra_map'.tr), Tab(text: 'rudra_mantras'.tr), Tab(text: 'rudra_music'.tr)]),
          const SizedBox(height: 10),
          Expanded(
            child: TabBarView(children: [_Party(values: values), const RudraMap(), const _Mantras(), const RudraMusic()]),
          ),
        ]),
      ),
    );
  }
}

const _tabular = [ui.FontFeature.tabularFigures()];

String _n(int? v) => v == null ? '?' : '$v';

class _Party extends StatelessWidget {
  const _Party({required this.values});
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
      Align(
        alignment: Alignment.centerRight,
        child: Text('${_n(values['money'])} Ragu',
            style: t.titleLarge?.copyWith(color: Snes.yellow, fontFeatures: _tabular)),
      ),
      for (final i in party) _Character(slot: i, values: values),
    ]);
  }
}

class _Character extends StatelessWidget {
  const _Character({required this.slot, required this.values});
  final int slot;
  final Map<String, int?> values;

  int? _v(String id) => values['$id.$slot'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: Snes.panel(color: Snes.surface),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('rudra_character'.trParams({'n': '${slot + 1}'}),
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Text('${'rudra_level'.tr} ${_n(_v('level'))}', style: t.titleMedium),
        ]),
        const SizedBox(height: 6),
        _Bar(label: 'rudra_hp'.tr, value: _v('hp'), max: _v('hp_max'), color: const Color(0xFF3DBA6A)),
        const SizedBox(height: 4),
        _Bar(label: 'rudra_mp'.tr, value: _v('mp'), max: _v('mp_max'), color: const Color(0xFF4C7EE8)),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 2, children: [
          for (final s in const ['strength', 'agility', 'speed', 'spirit'])
            Text('${'rudra_$s'.tr} ${_n(_v(s))}', style: t.bodyMedium?.copyWith(fontFeatures: _tabular)),
        ]),
        Text('rudra_next'.trParams({'n': _n(_v('to_next'))}),
            style: t.bodySmall?.copyWith(color: Snes.muted)),
      ]),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.value, required this.max, required this.color});
  final String label;
  final int? value;
  final int? max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = value, m = max;
    return Row(children: [
      SizedBox(width: 34, child: Text(label, style: t.labelLarge)),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: v == null || m == null || m == 0 ? 0 : (v / m).clamp(0.0, 1.0),
            minHeight: 12,
            color: color,
            backgroundColor: Snes.light ? Snes.edge : const Color(0xFF05052E),
          ),
        ),
      ),
      SizedBox(
        width: 96,
        child: Text('${_n(v)} / ${_n(m)}',
            textAlign: TextAlign.end, style: t.titleSmall?.copyWith(fontFeatures: _tabular)),
      ),
    ]);
  }
}

class _Mantras extends StatelessWidget {
  const _Mantras();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget heading(String key) => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(key.tr, style: t.titleMedium?.copyWith(color: Snes.lavender)),
        );
    return ListView(children: [
      heading('rudra_opposites'),
      for (final (a, b) in rudraOpposites)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Expanded(child: _Element(a)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.swap_horiz_rounded, color: Snes.muted),
            ),
            Expanded(child: _Element(b)),
          ]),
        ),
      const SizedBox(height: 4),
      Text('rudra_latin_note'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
    ]);
  }
}

class _Element extends StatelessWidget {
  const _Element(this.element);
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
        Text(element.root ?? '???', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(element.nameKey.tr,
              textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
        ),
      ]),
    );
  }
}
