import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../game_profile.dart';
import 'dkc_icons.dart';

/// Building blocks shared by the Donkey Kong Country panels.
/// Unknown values (address not confirmed yet, or read failed) show as "?".
class DkcColors {
  DkcColors._();
  static const gold = Color(0xFFFFC83D);
}

String dkcNum(int? v) => v == null ? '?' : '$v';

/// Game title (not translated) and the current level.
class DkcHeader extends StatelessWidget {
  const DkcHeader({super.key, required this.title, required this.level});

  final String title;
  final int? level;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          level == null ? 'level_unknown'.tr : 'level_number'.trParams({'n': '$level'}),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// K-O-N-G letters. [masks] are the bits of K, O, N, G in [bits] (default
/// bit 0 = K ... bit 3 = G). If [allMask] is set in [bits], all four are lit
/// (DKC1 clears the letter bits and sets 0x10 once KONG is complete).
class KongLetters extends StatelessWidget {
  const KongLetters({
    super.key,
    required this.bits,
    this.masks = const [0x01, 0x02, 0x04, 0x08],
    this.allMask,
  });

  final int? bits;
  final List<int> masks;
  final int? allMask;

  @override
  Widget build(BuildContext context) {
    const letters = ['K', 'O', 'N', 'G'];
    const tilts = [-0.12, 0.08, -0.06, 0.12];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: DkcLetter(
              bits == null ? '?' : letters[i],
              lit: bits != null &&
                  (bits! & masks[i] != 0 || (allMask != null && bits! & allMask! != 0)),
              tilt: tilts[i],
            ),
          ),
      ],
    );
  }
}

/// Icon + big value + label.
class DkcStat extends StatelessWidget {
  const DkcStat({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.lit,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, size: 40, color: lit ? DkcColors.gold : Colors.white38),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.headlineSmall),
        Text(label, style: theme.textTheme.labelMedium, textAlign: TextAlign.center),
      ],
    );
  }
}

/// "Level progress" label, bar from player X / level width, checkpoint star.
class LevelProgress extends StatelessWidget {
  const LevelProgress({
    super.key,
    required this.x,
    required this.width,
    required this.checkpoint,
  });

  final int? x;
  final int? width;
  final bool checkpoint;

  @override
  Widget build(BuildContext context) {
    final known = x != null && width != null && width! > 0;
    final value = known ? (x! / width!).clamp(0.0, 1.0) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('level_progress'.tr, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: value ?? 0,
                minHeight: 12,
                borderRadius: BorderRadius.circular(6),
                color: DkcColors.gold,
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.star,
                color: checkpoint ? DkcColors.gold : Colors.white24, size: 28),
            const SizedBox(width: 8),
            Text(value == null ? '?' : '${(value * 100).round()}%'),
          ],
        ),
      ],
    );
  }
}

/// "n of total RAM addresses not confirmed yet", hidden when all are.
class PendingAddressesNote extends StatelessWidget {
  const PendingAddressesNote({super.key, required this.profile});

  final GameProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = profile.watches.where((w) => !w.isConfirmed).length;
    if (pending == 0) return const SizedBox.shrink();
    return Text(
      'addresses_pending'.trParams({
        'n': '$pending',
        'total': '${profile.watches.length}',
      }),
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
    );
  }
}
