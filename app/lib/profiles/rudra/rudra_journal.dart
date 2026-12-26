import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_bestiary.dart';
import 'rudra_cast.dart';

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

/// "Where was I?" (recap() in dsnes_emu.cpp).
class RudraRecap {
  const RudraRecap(this.story, this.days, this.beasts, this.before, this.said, this.levels);
  final String story;
  final int days, beasts;

  /// Places, from old to new.
  final List<String> before;
  final List<(String, String)> said;
  final List<(String, int)> levels;
}

/// The notebook, from the emulator (nativeJournal in dsnes_emu.cpp).
class RudraJournal {
  const RudraJournal({this.version = 0, this.inside = false, this.place = '', this.entrances = const [], this.doors = const [],
      this.said = const [], this.heard = const {}, this.beasts = const [], this.people = const [], this.recap});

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

  /// Mantras named in the dialogues, and what is added to them, with the first things said of each.
  final Map<String, List<String>> heard;

  /// Enemies met in any of the stories.
  final List<RudraBeast> beasts;

  /// Those of the story met in this game.
  final List<RudraCastMember> people;

  final RudraRecap? recap;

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
    final heard = <String, List<String>>{};
    final beasts = <RudraBeast>[];
    final people = <RudraCastMember>[];
    List<String>? about;
    final passed = <String>[];
    final kept = <(String, String)>[];
    final levels = <(String, int)>[];
    for (final line in lines.skip(1)) {
      final f = line.split('\t');
      Offset at() => Offset((int.tryParse(f[1]) ?? 0) + 0.5, (int.tryParse(f[2]) ?? 0) + 0.5);
      switch (f) {
        case ['w', final into, final name, final part]:
          inside = into == '1';
          place = _place(name, part);
        case ['p', _, _, final entered, final name]: entrances.add(RudraSign(at(), entered == '1', name));
        case ['d', _, _, final outside, final name, ...final more]:
          doors.add(RudraDoor(at(), outside == '1', name.isEmpty && more.firstOrNull == '1' ? 'rudra_house'.tr : name));
        case ['t', final name, final part, final words]:
          said.add(RudraSaid(_place(name, part), words.replaceAll('\x1f', '\n')));
        case ['a', _, _, _, _]: about = f;
        case ['v', final name] when name.isNotEmpty: passed.add(name);
        case ['q', final who, final words]: kept.add((who, words));
        case ['u', final who, final level]: levels.add((who, int.tryParse(level) ?? 0));
        case ['h', final word, ...final more]:
          heard[word] = [
            for (final s in (more.firstOrNull ?? '').split('\x1e'))
              if (s.isNotEmpty) s.replaceAll('\x1f', '\n')
          ];
        case ['c', final who, final race, final drawn, final name, final where, final part, final story, final day]:
          people.add(RudraCastMember(int.tryParse(who) ?? 0, name, int.tryParse(race) ?? -1, drawn == '1', _place(where, part), story,
              int.tryParse(day) ?? 0));
        case ['b', final kind, final element, final type, final drawn, final name, final where, final part]:
          beasts.add(RudraBeast(int.tryParse(kind) ?? 0, name, int.tryParse(element) ?? 0, int.tryParse(type) ?? 0,
              drawn == '1', _place(where, part)));
      }
    }
    return RudraJournal(version: version, inside: inside, place: place, entrances: entrances, doors: doors, said: said,
        heard: heard, beasts: beasts, people: people,
        recap: about == null ? null : RudraRecap(about[1], int.tryParse(about[2]) ?? 0, int.tryParse(about[4]) ?? 0, passed, kept, levels));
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
    final list = said.isEmpty
        ? Center(
            child: Text((readable ? 'rudra_said_none' : 'rudra_said_unreadable').tr,
                textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Snes.muted)),
          )
        : ListView.builder(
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          onPressed: () => showDialog<void>(context: context, builder: (_) => RudraRecapDialog(journal)),
          child: Text('emu_recap_title'.tr),
        ),
      ),
      Expanded(child: list),
    ]);
  }
}

/// The same as the box that opens over the game after some days (Recap.kt).
class RudraRecapDialog extends StatelessWidget {
  const RudraRecapDialog(this.journal, {super.key});
  final RudraJournal journal;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = journal.recap;
    final where = journal.inside ? journal.place : 'emu_recap_world'.tr;
    List<Widget> part(String title, List<Widget> what) => [
          const SizedBox(height: 10),
          Text(title.tr, style: t.titleSmall?.copyWith(color: Snes.lavender)),
          ...what,
        ];
    return AlertDialog(
      title: Text('emu_recap_title'.tr),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: r == null
              ? Text('rudra_recap_none'.tr)
              : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text([if (r.story.isNotEmpty) 'emu_recap_story'.trParams({'n': r.story}), 'emu_recap_days'.trParams({'n': '${r.days}'})].join(' · ')),
                  if (where.isNotEmpty) ...part('emu_recap_here', [Text(where)]),
                  if (r.before.isNotEmpty) ...part('emu_recap_before', [Text(r.before.join(' → '))]),
                  if (r.said.isNotEmpty)
                    ...part('emu_recap_said', [
                      for (final (who, words) in r.said) RudraWords(RudraSaid('', who.isEmpty ? words : '$who: $words')),
                    ]),
                  if (r.beasts > 0 || r.levels.isNotEmpty)
                    ...part('emu_recap_done', [
                      Text([
                        if (r.beasts > 0) 'emu_recap_beasts'.trParams({'n': '${r.beasts}'}),
                        for (final (who, level) in r.levels) 'emu_recap_level'.trParams({'who': who, 'n': '$level'}),
                      ].join(' · ')),
                    ]),
                ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('rudra_recap_close'.tr))],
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
