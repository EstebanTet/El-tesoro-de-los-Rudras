import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../library/cover_service.dart';
import '../library/game_entry.dart';
import '../library/library_controller.dart';
import '../profiles/game_profile.dart';
import '../profiles/profile_registry.dart';
import '../ui/app_theme.dart';
import 'game_request.dart';
import 'settings_controller.dart';

/// Games with a bottom-screen panel, as a grid of cards: box art (from the
/// user's library when they have the game), title, what the panel shows.
class SupportedGamesSection extends StatelessWidget {
  const SupportedGamesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final registry = Get.find<ProfileRegistry>();
    final library =
        Get.isRegistered<LibraryController>() ? Get.find<LibraryController>() : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('supported_games_intro'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 165,
            mainAxisExtent: 285,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: registry.profiles.length,
          itemBuilder: (_, i) {
            final p = registry.profiles[i];
            return library == null
                ? _SupportedCard(profile: p, game: null)
                : Obx(() => _SupportedCard(
                      profile: p,
                      game: library.games.firstWhereOrNull((g) => g.profileId == p.id),
                    ));
          },
        ),
      ],
    );
  }
}

class _SupportedCard extends StatelessWidget {
  const _SupportedCard({required this.profile, required this.game});

  final GameProfile profile;

  /// The user's copy, if any (gives the box art).
  final GameEntry? game;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final g = game;
    return Container(
      decoration: BoxDecoration(
        color: Snes.surface,
        borderRadius: BorderRadius.circular(Snes.radius),
      ),
      // Border on top of the clipped content, so the box art does not
      // cover it in the rounded corners. Games in the library are marked by
      // the check on their box art only.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Snes.radius),
        border: Border.all(color: Snes.edge),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 100,
            child: ColoredBox(
              color: Colors.black,
              child: Stack(fit: StackFit.expand, children: [
                if (g != null)
                  FutureBuilder<Uint8List?>(
                    future: Get.find<CoverService>().cover(g, download: false),
                    builder: (_, snap) => snap.data == null
                        ? const _NoCover()
                        : Image.memory(snap.data!, fit: BoxFit.contain, gaplessPlayback: true),
                  )
                else
                  const _NoCover(),
                if (g != null)
                  Positioned(
                    right: 4,
                    top: 6,
                    child: Icon(Icons.check_circle_rounded, color: Snes.green, size: 22),
                  ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.2)),
                const SizedBox(height: 4),
                Text('game_desc_${profile.id}'.tr,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelSmall?.copyWith(color: Snes.muted, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoCover extends StatelessWidget {
  const _NoCover();

  @override
  Widget build(BuildContext context) => const Center(
        child: Icon(Icons.star_rounded, color: Snes.green, size: 48),
      );
}

/// Opens a prefilled GitHub issue asking for a new game.
class RequestGameSection extends GetView<SettingsController> {
  const RequestGameSection({super.key});

  Future<void> _request(String game) async {
    final ok = await launchUrl(GameRequest.issueUrl(game), mode: LaunchMode.externalApplication);
    if (!ok) {
      Get.snackbar('request_game'.tr, 'request_open_failed'.tr,
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final library =
        Get.isRegistered<LibraryController>() ? Get.find<LibraryController>() : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('request_intro'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        const SizedBox(height: 20),
        Text('request_other'.tr, style: t.titleMedium),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: controller.requestCtrl,
              textInputAction: TextInputAction.send,
              onSubmitted: _request,
              decoration: InputDecoration(
                hintText: 'request_hint'.tr,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: () => _request(controller.requestCtrl.text),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text('request_button'.tr),
          ),
        ]),
        if (library != null) ...[
          const SizedBox(height: 28),
          Text('request_from_library'.tr, style: t.titleMedium),
          const SizedBox(height: 10),
          Obx(() {
            final games = library.games.where((g) => !g.isCompatible).toList()
              ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
            if (games.isEmpty) {
              return Text('request_none'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted));
            }
            return Column(children: [
              for (final g in games)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Material(
                    color: Snes.surface,
                    borderRadius: BorderRadius.circular(Snes.radius),
                    child: ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Snes.radius)),
                      title: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                      onTap: () => _request(g.title),
                    ),
                  ),
                ),
            ]);
          }),
        ],
      ],
    );
  }
}
