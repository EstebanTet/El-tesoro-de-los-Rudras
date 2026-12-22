import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/status_text.dart';
import '../profiles/profile_engine.dart';
import '../profiles/rudra/rudra_panel.dart';
import '../ui/app_theme.dart';
import 'achievements_controller.dart';
import 'achievements_view.dart';

/// Bottom screen root: the game's panel, or its achievements.
class BottomPage extends GetView<ProfileEngine> {
  const BottomPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GameWindow(
        child: SafeArea(child: Obx(() {
          final ra = Get.find<AchievementsController>();
          if (!controller.hasGame) {
            return Column(children: [_StatusStrip(), const Expanded(child: _Waiting())]);
          }
          final values = Map.of(controller.values);
          final tab = ra.enabled ? ra.tab.value : BottomTab.panel;
          return Column(children: [
            _StatusStrip(),
            if (ra.enabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SegmentedButton<BottomTab>(
                  segments: [
                    ButtonSegment(
                        value: BottomTab.panel,
                        icon: const Icon(Icons.dashboard),
                        label: Text('tab_panel'.tr)),
                    ButtonSegment(
                        value: BottomTab.achievements,
                        icon: const Icon(Icons.emoji_events),
                        label: Text('tab_achievements'.tr)),
                  ],
                  selected: {tab},
                  onSelectionChanged: (v) => ra.tab.value = v.first,
                ),
              ),
            Expanded(
              child: tab == BottomTab.achievements
                  ? const AchievementsView()
                  : RudraPanel(values: values),
            ),
          ]);
        })),
      ),
    );
  }
}

/// While no game runs.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/branding/logo.webp', width: 144, height: 144, filterQuality: FilterQuality.none),
          const SizedBox(height: 20),
          Text('waiting_game'.tr,
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        ]),
      );
}

class _StatusStrip extends GetView<ProfileEngine> {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final ok = controller.hasGame;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Snes.edge)),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: ok ? Snes.green : Snes.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                statusLabel(controller.status.value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: ok ? Snes.muted : Snes.red,
                    ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
