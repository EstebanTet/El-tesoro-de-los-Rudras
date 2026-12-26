import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import 'rudra_bestiary.dart';
import 'rudra_figure.dart';

/// Someone of the story already met (cast.h).
class RudraCastMember {
  const RudraCastMember(this.number, this.name, this.race, this.drawn, this.place, this.story, this.day);
  final int number;
  final String name;

  /// One of [races], or -1 while the game has not told it.
  final int race;

  /// Whether the game's drawing of them is known.
  final bool drawn;

  /// Where and in whose story they were met; empty when it is not known.
  final String place, story;
  final int day;

  /// As in cast.h.
  static const races = [
    'rudra_race_human',
    'rudra_race_giant',
    'rudra_race_danan',
    'rudra_race_reptile',
    'rudra_race_water',
    'rudra_race_other',
  ];

  /// Who they are, in a line or two and without telling the story.
  String? get about => 'rudra_who_$number'.trOrNull;

  String get raceName => races.elementAtOrNull(race < 0 ? races.length : race) ?? 'rudra_race_unknown';
}

extension on String {
  String? get trOrNull => tr == this ? null : tr;
}

/// The people met: their names by race, and what is known of the one touched.
class RudraCast extends StatelessWidget {
  const RudraCast({super.key, required this.people, required this.channel});

  final List<RudraCastMember> people;
  final MethodChannel channel;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) {
      return Center(
        child: Text('rudra_cast_none'.tr,
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Snes.muted)),
      );
    }
    return RudraIndex(
      groups: [
        for (final race in [...RudraCastMember.races, 'rudra_race_unknown'])
          if ([for (final p in people) if (p.raceName == race) p.name] case final names when names.isNotEmpty)
            (race.tr, names),
      ],
      hint: 'rudra_beasts_touch'.tr,
      about: (name) => [for (final p in people) if (p.name == name) _card(p)],
    );
  }

  Widget _card(RudraCastMember p) => RudraCard(title: p.name, children: [
        if (p.drawn) Center(child: RudraFigure(key: ValueKey(p.number), number: -1000 - p.number, channel: channel, width: 96)),
        if (p.about case final about?)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Text(about, textAlign: TextAlign.center, style: Get.textTheme.bodyLarge),
          ),
        RudraFact('rudra_race', p.raceName.tr),
        if (p.place.isNotEmpty) RudraFact('rudra_cast_place', p.place),
        if (p.story.isNotEmpty)
          RudraFact('rudra_cast_story', p.day > 0 ? '${p.story} · ${'rudra_day'.trParams({'n': '${p.day}'})}' : p.story),
      ]);
}
