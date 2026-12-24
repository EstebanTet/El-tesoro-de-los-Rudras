import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_battle.dart';
import 'rudra_bestiary.dart';

/// Something said in the game, and where.
class RudraSaid {
  const RudraSaid(this.place, this.text);
  final String place, text;

  /// Who speaks and what, one after another. Each starts a line ("Huey: ..."); null when nobody is named.
  List<(String?, String)> get turns {
    final names = _name.allMatches(text).toList();
    final first = names.isEmpty ? text.length : names.first.start;
    return [
      if (first > 0) (null, text.substring(0, first).trimRight()),
      for (final (i, n) in names.indexed)
        (n[1], text.substring(n.end, i + 1 < names.length ? names[i + 1].start : text.length).trimRight()),
    ];
  }

  static final _name = RegExp(r'^([^.!?¡¿…,:\n]{1,16}):(?: |$)', multiLine: true);
}

/// A town, a cave... seen in the world.
class RudraSign {
  const RudraSign(this.at, this.entered, this.name);
  final Offset at;
  final bool entered;
  final String name;
}

/// A door gone through, on the map of the area.
class RudraDoor {
  const RudraDoor(this.at, this.outside, this.name);
  final Offset at;
  final bool outside;

  /// Empty when it leads to a place with no name.
  final String name;
}

/// The notebook, from the emulator (nativeJournal in dsnes_emu.cpp).
class RudraJournal {
  const RudraJournal({this.version = 0, this.inside = false, this.place = '', this.entrances = const [], this.doors = const [],
      this.said = const [], this.mantras = const [], this.heard = const [], this.beasts = const []});

  final int version;

  /// In a town, a cave... instead of out in the world.
  final bool inside;

  /// Its name; empty out in the world and while it is not known.
  final String place;

  /// Places known in the world, by the block of their entrance.
  final List<RudraSign> entrances;
  final List<RudraDoor> doors;

  /// From old to new.
  final List<RudraSaid> said;

  /// Written by anyone in any of the stories.
  final List<RudraMantra> mantras;

  /// Mantras named in the dialogues and not written yet.
  final List<String> heard;

  /// Enemies met in any of the stories.
  final List<RudraBeast> beasts;

  static String _place(String name, String part) => [name, part].where((s) => s.isNotEmpty).join(' · ');

  /// `before` when nothing has changed or the answer is not one.
  static RudraJournal parse(String? text, RudraJournal before) {
    final lines = (text ?? '').split('\n');
    final version = int.tryParse(lines.first);
    if (version == null || version == before.version || lines.length < 2) return before;
    var place = '';
    var inside = false;
    final entrances = <RudraSign>[];
    final doors = <RudraDoor>[];
    final said = <RudraSaid>[];
    final mantras = <RudraMantra>[];
    final heard = <String>[];
    final beasts = <RudraBeast>[];
    for (final line in lines.skip(1)) {
      final f = line.split('\t');
      Offset at() => Offset((int.tryParse(f[1]) ?? 0) + 0.5, (int.tryParse(f[2]) ?? 0) + 0.5);
      switch (f) {
        case ['w', final into, final name, final part]:
          inside = into == '1';
          place = _place(name, part);
        case ['p', _, _, final entered, final name]: entrances.add(RudraSign(at(), entered == '1', name));
        case ['d', _, _, final outside, final name]: doors.add(RudraDoor(at(), outside == '1', name));
        case ['t', final name, final part, final words]:
          said.add(RudraSaid(_place(name, part), words.replaceAll('\x1f', '\n')));
        case ['m', final name, final element, final power, final cost, final all, final about, ...final more]:
          mantras.add(RudraMantra(mantras.length + 1, name, int.tryParse(element) ?? 0, int.tryParse(power) ?? 0,
              int.tryParse(cost) ?? 0, all == '1', about,
              int.tryParse(more.isEmpty ? element : more.first) ?? 0));
        case ['h', final word]: heard.add(word);
        case ['b', final kind, final element, final type, final drawn, final name, final where, final part]:
          beasts.add(RudraBeast(int.tryParse(kind) ?? 0, name, int.tryParse(element) ?? 0, int.tryParse(type) ?? 0,
              drawn == '1', _place(where, part)));
      }
    }
    return RudraJournal(version: version, inside: inside, place: place, entrances: entrances, doors: doors, said: said,
        mantras: mantras, heard: heard, beasts: beasts);
  }
}

/// What has been said lately, newest first, under the place where it was.
class RudraDialogues extends StatelessWidget {
  const RudraDialogues({super.key, required this.journal, this.readable = true});

  final RudraJournal journal;
  final bool readable;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final said = journal.said;
    if (said.isEmpty) {
      return Center(
        child: Text((readable ? 'rudra_said_none' : 'rudra_said_unreadable').tr,
            textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    return ListView.builder(
      itemCount: said.length,
      itemBuilder: (context, i) {
        final s = said[said.length - 1 - i];
        final heading = s.place.isNotEmpty && (i == 0 || said[said.length - i].place != s.place);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (heading)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(s.place, style: t.titleSmall?.copyWith(color: Snes.lavender)),
            ),
          RudraWords(s),
        ]);
      },
    );
  }
}

class RudraWords extends StatelessWidget {
  const RudraWords(this.said, {super.key, this.lines});
  final RudraSaid said;

  /// At most.
  final int? lines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: Snes.panel(color: Snes.surface),
      child: Text.rich(
        TextSpan(children: [
          for (final (i, (who, words)) in said.turns.indexed) ...[
            if (i > 0) const TextSpan(text: '\n'),
            if (who != null) TextSpan(text: '$who: ', style: TextStyle(color: Snes.yellow)),
            TextSpan(text: words),
          ],
        ]),
        maxLines: lines,
        overflow: lines == null ? null : TextOverflow.ellipsis,
        style: t.bodyLarge,
      ),
    );
  }
}
