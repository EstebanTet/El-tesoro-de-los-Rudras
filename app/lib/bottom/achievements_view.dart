import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/retroachievements/ra_models.dart';
import '../settings/ra_emulator_login_card.dart';
import 'achievements_controller.dart';

/// RetroAchievements progress for the running game (bottom screen).
class AchievementsView extends GetView<AchievementsController> {
  const AchievementsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.needsEmulatorLogin) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: RaEmulatorLoginCard(login: controller.login),
        );
      }
      final p = controller.progress.value;
      final err = controller.error.value;
      if (p == null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (controller.loading.value)
                const CircularProgressIndicator()
              else
                Icon(Icons.emoji_events_outlined,
                    size: 56, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 16),
              Text(
                err?.tr ?? (controller.loading.value ? 'ra_loading'.tr : 'ra_waiting_game'.tr),
                textAlign: TextAlign.center,
              ),
              if (err != null && err != 'ra_no_game') ...[
                const SizedBox(height: 12),
                FilledButton.tonal(onPressed: controller.refresh, child: Text('retry'.tr)),
              ],
            ]),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            progress: p,
            loading: controller.loading.value,
            onRefresh: controller.unsupportedVersion.value ? null : controller.refresh,
          ),
          if (controller.unsupportedVersion.value) const _UnsupportedVersionNotice(),
          if (err != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(err.tr, style: const TextStyle(color: Colors.orangeAccent)),
            ),
          Expanded(
            child: p.achievements.isEmpty
                ? Center(child: Text('ra_no_achievements'.tr))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: p.achievements.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _AchievementTile(a: p.achievements[i]),
                  ),
          ),
        ],
      );
    });
  }
}

class _UnsupportedVersionNotice extends StatelessWidget {
  const _UnsupportedVersionNotice();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline, color: scheme.outline),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ra_unsupported_title'.tr, style: t.titleSmall),
                const SizedBox(height: 4),
                Text('ra_unsupported_body'.tr, style: t.bodySmall),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.progress, required this.loading, required this.onRefresh});
  final RaGameProgress progress;
  final bool loading;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = progress;
    final ratio = p.total == 0 ? 0.0 : p.earned / p.total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(children: [
        if (p.imageIcon != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.network(raImageUrl(p.imageIcon),
                width: 56, height: 56, errorBuilder: (_, _, _) => const SizedBox(width: 56)),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.title, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              'ra_progress'.trParams({
                'earned': '${p.earned}',
                'total': '${p.total}',
                'points': '${p.earnedPoints}',
                'max': '${p.points}',
              }),
              style: t.bodySmall,
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: const Color(0xFFFFC83D),
            ),
          ]),
        ),
        if (onRefresh != null)
          IconButton(
            tooltip: 'rescan'.tr,
            onPressed: loading ? null : onRefresh,
            icon: loading
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
          ),
      ]),
    );
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.a});
  final RaAchievement a;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: a.earned ? const Color(0x22FFC83D) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.network(a.badgeUrl,
              width: 56,
              height: 56,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox(
                  width: 56, height: 56, child: Icon(Icons.emoji_events))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: t.titleSmall),
            Text(a.description, style: t.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
            if (a.type == 'missable')
              Text('ra_missable'.tr,
                  style: t.labelSmall?.copyWith(color: Colors.orangeAccent)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(children: [
          Text('${a.points}', style: t.titleMedium),
          Icon(
            a.earnedHardcore
                ? Icons.workspace_premium
                : (a.earned ? Icons.check_circle : Icons.lock_outline),
            size: 18,
            color: a.earned ? const Color(0xFFFFC83D) : Colors.white38,
          ),
        ]),
      ]),
    );
  }
}
