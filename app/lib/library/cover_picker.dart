import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'cover_matcher.dart';
import 'cover_service.dart';
import 'game_entry.dart';
import 'library_controller.dart';

/// One picture the player can use as a game's cover.
class CoverOption {
  const CoverOption({required this.labelKey, required this.source, required this.bytes});

  /// Translation key: box art, title screen or in-game.
  final String labelKey;

  /// Where it comes from (a service name, not translated).
  final String source;
  final Uint8List bytes;
}

/// Finds the pictures a game can use as its cover: libretro thumbnails (box
/// art, title screen, in-game) and, with an account, RetroAchievements'.
class CoverPickerController extends GetxController {
  CoverPickerController(this.game);

  final GameEntry game;
  final library = Get.find<LibraryController>();
  final covers = Get.find<CoverService>();

  final options = <CoverOption>[].obs;
  final loading = true.obs;
  final busy = false.obs;
  final hasCustom = false.obs;

  static const libretroSource = 'libretro';
  static const raSource = 'RetroAchievements';

  @override
  void onInit() {
    super.onInit();
    covers.hasCustom(game).then((v) => hasCustom.value = v);
    _load();
  }

  Future<void> _load() async {
    // Fixed order whatever finishes first: libretro, then RetroAchievements.
    final found = List<CoverOption?>.filled(6, null);
    void put(int i, String key, String source, Uint8List? b) {
      if (b == null || b.isEmpty || isClosed) return;
      found[i] = CoverOption(labelKey: key, source: source, bytes: b);
      options.assignAll(found.whereType<CoverOption>());
    }

    await Future.wait([
      covers.libretro(game, CoverMatcher.boxarts).then((b) => put(0, 'cover_box', libretroSource, b)),
      covers.libretro(game, CoverMatcher.titles).then((b) => put(1, 'cover_title_screen', libretroSource, b)),
      covers.libretro(game, CoverMatcher.snaps).then((b) => put(2, 'cover_in_game', libretroSource, b)),
      _retroAchievements(put),
    ]);
    if (!isClosed) loading.value = false;
  }

  Future<void> _retroAchievements(
      void Function(int, String, String, Uint8List?) put) async {
    try {
      final client = library.raClient();
      final id = await library.raGameId(game);
      if (client == null || id == null) return;
      final images = await client.gameImages(id);
      Future<void> one(int i, String key, String url) async {
        if (url.isEmpty) return;
        put(i, key, raSource, await covers.download(Uri.parse(url)));
      }

      await Future.wait([
        one(3, 'cover_box', images.boxArt),
        one(4, 'cover_title_screen', images.title),
        one(5, 'cover_in_game', images.inGame),
      ]);
    } catch (_) {
      // No account, no network or no set: libretro's pictures only.
    }
  }

  Future<void> choose(Uint8List bytes) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await covers.setCustom(game, bytes);
      library.coverChanged();
      Get.back();
    } catch (_) {
      Get.snackbar('cover_change'.tr, 'cover_pick_failed'.tr, snackPosition: SnackPosition.BOTTOM);
    } finally {
      busy.value = false;
    }
  }

  Future<void> fromGallery() async {
    final bytes = await library.bridge.pickImage();
    if (bytes != null) await choose(bytes);
  }

  Future<void> automatic() async {
    if (busy.value) return;
    busy.value = true;
    try {
      await covers.clearCustom(game);
      library.coverChanged();
      Get.back();
    } finally {
      busy.value = false;
    }
  }
}

/// Dialog to change a game's cover.
class CoverPickerDialog extends StatelessWidget {
  const CoverPickerDialog({super.key, required this.game});
  final GameEntry game;

  static Future<void> show(GameEntry game) async {
    final tag = game.uri;
    Get.put(CoverPickerController(game), tag: tag);
    await Get.dialog<void>(CoverPickerDialog(game: game));
    Get.delete<CoverPickerController>(tag: tag);
  }

  @override
  Widget build(BuildContext context) {
    final c = Get.find<CoverPickerController>(tag: game.uri);
    final t = Theme.of(context).textTheme;
    return Dialog(
      backgroundColor: Snes.surface,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('cover_change'.tr, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('cover_help'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
              const SizedBox(height: 14),
              Flexible(
                child: Obx(() {
                  final list = c.options;
                  if (list.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: c.loading.value
                            ? const CircularProgressIndicator()
                            : Text('cover_none_found'.tr,
                                textAlign: TextAlign.center,
                                style: t.bodyMedium?.copyWith(color: Snes.muted)),
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final (i, o) in list.indexed)
                          _OptionCard(
                            option: o,
                            autofocus: i == 0,
                            onTap: c.busy.value ? null : () => c.choose(o.bytes),
                          ),
                        if (c.loading.value)
                          const SizedBox(
                            width: 150,
                            height: 170,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),
              Obx(() => Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (c.hasCustom.value)
                        TextButton.icon(
                          onPressed: c.busy.value ? null : c.automatic,
                          icon: const Icon(Icons.restart_alt_rounded),
                          label: Text('cover_auto'.tr),
                        ),
                      OutlinedButton.icon(
                        onPressed: c.busy.value ? null : c.fromGallery,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text('cover_gallery'.tr),
                      ),
                      TextButton(onPressed: Get.back, child: Text('cancel'.tr)),
                    ],
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.option, required this.onTap, this.autofocus = false});
  final CoverOption option;
  final VoidCallback? onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: 150,
      child: Material(
        color: Snes.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          autofocus: autofocus,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 120,
                color: Colors.black,
                child: Image.memory(option.bytes, fit: BoxFit.contain, gaplessPlayback: true),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.labelKey.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                    Text(option.source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelSmall?.copyWith(color: Snes.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
