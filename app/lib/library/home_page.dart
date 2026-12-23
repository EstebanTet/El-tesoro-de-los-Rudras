import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'library_controller.dart';

/// First page: asks for the folder with the player's ROM, then opens the game.
class HomePage extends GetView<LibraryController> {
  const HomePage({super.key});

  static const cover = AssetImage('assets/branding/cover.webp');
  static const night = Color(0xFF120A2E);
  static const _blue = Color(0xE6120C4A);

  Future<void> _choose() async {
    if (await controller.pickFolder()) await controller.openGame();
  }

  Future<void> _again() async {
    await controller.scan();
    await controller.openGame();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget button(String key, IconData icon, VoidCallback onPressed, {bool main = false}) => SizedBox(
          width: 320,
          child: main
              ? FilledButton.icon(
                  autofocus: true, onPressed: onPressed, icon: Icon(icon), label: Text(key.tr))
              : OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
                  onPressed: onPressed, icon: Icon(icon), label: Text(key.tr)),
        );
    return Scaffold(
      backgroundColor: night,
      body: Stack(fit: StackFit.expand, children: [
        // The same drawing as the game's first page, so that opening looks like one thing.
        const Image(image: cover, fit: BoxFit.cover, filterQuality: FilterQuality.none),
        SafeArea(
          child: Obx(() {
            final found = controller.game.value != null;
            final busy = controller.loading.value || controller.launching.value;
            final text = switch ((busy, found, controller.error.value, controller.hasFolder)) {
              (true, _, _, _) => 'home_searching',
              (_, true, _, _) => null,
              (_, _, final String error, _) => error,
              (_, _, _, true) => 'home_not_found',
              _ => 'home_welcome',
            };
            final languages = Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
              for (final (code, name) in const [('en', 'English'), ('es', 'Español'), ('ja', '日本語')])
                ChoiceChip(
                  label: Text(name,
                      style:
                          TextStyle(fontSize: 14, color: controller.gameLanguage == code ? Snes.gold : Colors.white)),
                  showCheckmark: false,
                  backgroundColor: _blue,
                  selectedColor: _blue,
                  selected: controller.gameLanguage == code,
                  onSelected: (_) => controller.chooseLanguage(code),
                ),
            ]);
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(alignment: Alignment.centerRight, child: languages),
                Expanded(
                  child: Row(children: [
                    // On the left, where the drawing leaves the sky free.
                    Expanded(
                      flex: 11,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: SingleChildScrollView(
                          child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: Text(
                                'emu_start_heading'.tr,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'TitulosPixel',
                                  fontSize: 24,
                                  height: 1.5,
                                  color: Snes.gold,
                                  shadows: [Shadow(offset: Offset(2, 2))],
                                ),
                              ),
                            ),
                            if (text != null)
                              Container(
                                constraints: const BoxConstraints(maxWidth: 460),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: Snes.panel(color: _blue, border: GameWindow.frame),
                                child: Text(text.tr,
                                    textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Colors.white)),
                              ),
                            if (busy)
                              const CircularProgressIndicator(color: Snes.gold)
                            else ...[
                              if (found)
                                button('emu_start_play', Icons.play_arrow_rounded, controller.openGame, main: true)
                              else ...[
                                button(controller.hasFolder ? 'change_folder' : 'choose_folder',
                                    Icons.folder_rounded, _choose, main: true),
                                if (controller.hasFolder) button('rescan', Icons.refresh_rounded, _again),
                              ],
                              button('settings', Icons.tune_rounded, () => Get.toNamed('/settings')),
                            ],
                          ]),
                        ),
                      ),
                    ),
                    if (MediaQuery.orientationOf(context) == Orientation.landscape) const Spacer(flex: 9),
                  ]),
                ),
              ]),
            );
          }),
        ),
        Positioned(
          right: 12,
          bottom: 4,
          child: Obx(() => Text(controller.version.value == null ? '' : 'v${controller.version.value}',
              style: t.bodyMedium?.copyWith(color: Colors.white, shadows: const [Shadow(offset: Offset(1, 1))]))),
        ),
      ]),
    );
  }
}
