import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../common/dkc_widgets.dart' show PendingAddressesNote;
import '../game_profile.dart';

/// Bottom-screen panel for Mighty Morphin Power Rangers: The Movie: stage,
/// difficulty, continues and score, the boss and its health during a boss
/// fight, and for each player the ranger, health, POWER bar and lives.
class MmprPanel extends StatefulWidget {
  const MmprPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  @override
  State<MmprPanel> createState() => _MmprPanelState();
}

class _MmprPanelState extends State<MmprPanel> {
  // Highest boss health of the current fight: the bar's 100 %. Kept here, not
  // in observable state, because it only changes together with [values].
  final _bossPeak = MmprBossPeak();

  @override
  Widget build(BuildContext context) {
    final v = widget.values;
    final bossOn = (v['boss_bar'] ?? 0) != 0;
    final bossFraction = _bossPeak.update(bossOn ? v['boss_hp'] : null);
    final stage = mmprStage(v['area']);
    final twoPlayers = mmprPlayerTwoIn(v['p2_status']);
    final escape = mmprEscapeSeconds(v['area'], v['escape_timer']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Cell(label: 'mmpr_stage'.tr, value: stage?.label ?? '?'),
              ),
              Expanded(
                child: _Cell(label: 'mmpr_difficulty'.tr, value: mmprDifficulty(v['difficulty'])),
              ),
              Expanded(
                child: _Cell(label: 'mmpr_continues'.tr, value: _n(v['continues'])),
              ),
              Expanded(
                flex: 2,
                child: _Cell(label: 'mmpr_score'.tr, value: mmprScore(v['score']), align: CrossAxisAlignment.end),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (bossOn)
            _BossCard(name: stage?.boss, hp: v['boss_hp'], fraction: bossFraction)
          else if (escape != null)
            _EscapeCard(seconds: escape),
          if (bossOn || escape != null) const SizedBox(height: 10),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _PlayerCard(player: 1, values: v)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: twoPlayers
                          ? _PlayerCard(player: 2, values: v)
                          : _PressStartCard(available: mmprPlayerTwoAvailable(v['p2_status'])),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const CropToggle(),
          PendingAddressesNote(profile: widget.profile),
        ],
      ),
    );
  }
}

/// Where the game is, from the area byte ($0390).
class MmprStage {
  const MmprStage(this.stage, this.area, this.boss);

  /// 1-7; 7 is Ivan Ooze's lair.
  final int stage;

  /// Area within the stage, from 1.
  final int area;

  /// The stage's boss, as the RetroAchievements set names it.
  final String boss;

  String get label => stage == 7 ? '7' : '$stage-$area';
}

/// First area of each stage in $0390, from the code note: stage 1 is 01h-04h,
/// stage 2 05h-07h, stage 3 08h-0Ah, stage 4 0Bh-0Dh, stage 5 0Eh-11h,
/// stage 6 12h-15h and 16h is the final boss.
const _stageStarts = [0x01, 0x05, 0x08, 0x0B, 0x0E, 0x12, 0x16];

const _bosses = ['Mirror Maniac', 'Cannon Top', 'Skelerena', 'Magnet Brain', 'Silver Horn', 'Main Frame', 'Ivan Ooze'];

MmprStage? mmprStage(int? area) {
  if (area == null || area < 1 || area > 0x16) return null;
  var i = _stageStarts.length - 1;
  while (_stageStarts[i] > area) {
    i--;
  }
  return MmprStage(i + 1, area - _stageStarts[i] + 1, _bosses[i]);
}

/// The ranger in play ($19F2 / $19F6): the teenager before morphing, the
/// Ranger after. Null for an unknown value.
({String name, Color color, bool morphed})? mmprRanger(int? v) => switch (v) {
  0x00 => (name: 'Rocky', color: _red, morphed: false),
  0x01 => (name: 'Billy', color: _blue, morphed: false),
  0x02 => (name: 'Kimberly', color: _pink, morphed: false),
  0x03 => (name: 'Adam', color: _black, morphed: false),
  0x04 => (name: 'Aisha', color: _yellow, morphed: false),
  0x05 => (name: 'Tommy', color: _white, morphed: false),
  0x06 => (name: 'Red Ranger', color: _red, morphed: true),
  0x07 => (name: 'Blue Ranger', color: _blue, morphed: true),
  0x08 => (name: 'Pink Ranger', color: _pink, morphed: true),
  0x09 => (name: 'Black Ranger', color: _black, morphed: true),
  0x0A => (name: 'Yellow Ranger', color: _yellow, morphed: true),
  0x0B => (name: 'White Ranger', color: _white, morphed: true),
  _ => null,
};

const _red = Color(0xFFE5484D);
const _blue = Color(0xFF4C7EE8);
const _pink = Color(0xFFF07AB0);
const _black = Color(0xFF8E8A99);
const _yellow = Color(0xFFF5C02E);
const _white = Color(0xFFF1F0F5);

/// Player 2 has joined ($0624: 01h alive, 05h choosing a ranger); 02h is a
/// one-player game and 07h "not available".
bool mmprPlayerTwoIn(int? status) => status == 0x01 || status == 0x05;

/// Player 2 can join with START ($0624 02h, "2P AVAILABLE" on the HUD); 07h
/// is "not available".
bool mmprPlayerTwoAvailable(int? status) => status == 0x02;

/// Health boxes on the HUD ($0628 / $062C): one per point, 5 when full.
const mmprHealthBoxes = 5;

int mmprBoxes(int? hp) => (hp ?? 0).clamp(0, mmprHealthBoxes);

/// POWER bar ($062A / $062E): 6 parts of 4 points; full from 18h, when the
/// game flashes it.
const mmprPowerParts = 6;
const mmprPowerFull = 0x18;

int mmprPowerFilled(int? v) => ((v ?? 0) ~/ 4).clamp(0, mmprPowerParts);

bool mmprPowerReady(int? v) => (v ?? 0) >= mmprPowerFull;

/// Score, already decoded from its three BCD bytes, as the HUD's six digits.
String mmprScore(int? v) => v == null ? '?' : '$v';

String mmprDifficulty(int? v) => switch (v) {
  0 => 'mmpr_normal'.tr,
  2 => 'mmpr_hard'.tr,
  _ => '?',
};

/// Seconds left to escape Ivan Ooze's lair ($03C9, BCD) once the final boss
/// falls; null outside the final area or when the timer is not running.
int? mmprEscapeSeconds(int? area, int? timer) => area == 0x16 && timer != null && timer > 0 ? timer : null;

/// The highest boss health seen since the boss bar appeared: the game draws
/// a bar per phase, in its own colour, so a fixed maximum would be wrong.
class MmprBossPeak {
  int _peak = 0;

  /// Feeds the boss health (null when no boss bar is shown) and returns the
  /// fraction of the bar to fill.
  double update(int? hp) {
    if (hp == null) {
      _peak = 0;
      return 0;
    }
    if (hp > _peak) _peak = hp;
    return _peak == 0 ? 0 : hp / _peak;
  }
}

String _n(int? v) => v == null ? '?' : '$v';

const _tabular = [ui.FontFeature.tabularFigures()];

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value, this.align = CrossAxisAlignment.start});
  final String label;
  final String value;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.labelMedium?.copyWith(color: Snes.muted),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular),
        ),
      ],
    );
  }
}

BoxDecoration _card() => BoxDecoration(
  color: Snes.surface,
  borderRadius: BorderRadius.circular(Snes.radius),
  border: Border.all(color: Snes.edge),
);

class _BossCard extends StatelessWidget {
  const _BossCard({required this.name, required this.hp, required this.fraction});
  final String? name;
  final int? hp;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: _card(),
      child: Row(
        children: [
          Flexible(
            flex: 2,
            child: Text(
              name ?? 'mmpr_boss'.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: Snes.red),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 12,
                color: Snes.red,
                backgroundColor: Snes.surfaceHigh,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _n(hp),
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular),
          ),
        ],
      ),
    );
  }
}

class _EscapeCard extends StatelessWidget {
  const _EscapeCard({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: _card(),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'mmpr_escape'.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Snes.yellow),
            ),
          ),
          Text(
            '$seconds',
            style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontFeatures: _tabular),
          ),
        ],
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.player, required this.values});
  final int player;
  final Map<String, int?> values;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = 'p$player';
    final ranger = mmprRanger(values['${p}_character']);
    final color = ranger?.color ?? Snes.lavender;
    final power = values['${p}_power'];
    final choosing = player == 2 && values['p2_status'] == 0x05;
    final label = t.labelMedium?.copyWith(color: Snes.muted);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'mmpr_player'.trParams({'n': '$player'}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: label,
                ),
              ),
              Text('mmpr_lives'.tr, style: label),
              const SizedBox(width: 4),
              Text(
                '×${_n(values['${p}_lives'])}',
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontFeatures: _tabular),
              ),
            ],
          ),
          Text(
            choosing ? 'mmpr_choosing'.tr : ranger?.name ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 8),
          Text('mmpr_health'.tr, maxLines: 1, overflow: TextOverflow.ellipsis, style: label),
          const SizedBox(height: 4),
          _Segments(count: mmprHealthBoxes, filled: mmprBoxes(values['${p}_health']), color: _pink, height: 18),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('mmpr_power'.tr, maxLines: 1, overflow: TextOverflow.ellipsis, style: label),
              ),
              if (mmprPowerReady(power))
                Flexible(
                  child: Text(
                    'mmpr_power_ready'.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelMedium?.copyWith(color: Snes.yellow, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _Segments(count: mmprPowerParts, filled: mmprPowerFilled(power), color: Snes.purple, height: 12),
        ],
      ),
    );
  }
}

/// Player 2's side of the HUD while nobody plays it: "PRESS START!" and
/// "2P AVAILABLE", or not available.
class _PressStartCard extends StatelessWidget {
  const _PressStartCard({required this.available});
  final bool available;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _card(),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'mmpr_player'.trParams({'n': '2'}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.labelMedium?.copyWith(color: Snes.muted),
          ),
          const SizedBox(height: 6),
          Text(
            available ? 'PRESS START!' : 'mmpr_p2_unavailable'.tr,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: available ? Snes.yellow : Snes.muted),
          ),
          if (available)
            Text(
              '2P AVAILABLE',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.labelLarge?.copyWith(color: _blue, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}

/// A row of boxes, like the game's health boxes and POWER bar.
class _Segments extends StatelessWidget {
  const _Segments({required this.count, required this.filled, required this.color, required this.height});
  final int count;
  final int filled;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < count; i++)
        Expanded(
          child: Container(
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: i < filled ? color : Snes.surfaceHigh,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Snes.edge),
            ),
          ),
        ),
    ],
  );
}
