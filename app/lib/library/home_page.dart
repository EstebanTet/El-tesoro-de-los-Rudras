import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'game_logo.dart';
import 'library_controller.dart';

/// First page: asks for the folder with the player's ROM, then opens the game.
class HomePage extends GetView<LibraryController> {
  const HomePage({super.key});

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
              : OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(key.tr)),
        );
    return Scaffold(
      body: GameWindow(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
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
                  return Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
                    Wrap(alignment: WrapAlignment.center, spacing: 10, children: [
                      for (final (code, name) in const [('en', 'English'), ('es', 'Español'), ('ja', '日本語')])
                        ChoiceChip(
                          label: Text(name,
                              style: TextStyle(
                                  fontSize: 14, color: controller.gameLanguage == code ? Snes.gold : Snes.text)),
                          showCheckmark: false,
                          selectedColor: Snes.surface,
                          selected: controller.gameLanguage == code,
                          onSelected: (_) => controller.chooseLanguage(code),
                        ),
                    ]),
                    GameLogo(key: ValueKey(controller.gameLanguage)),
                    if (text != null) Text(text.tr, textAlign: TextAlign.center, style: t.bodyLarge),
                    if (busy)
                      const CircularProgressIndicator()
                    else ...[
                      if (found)
                        button('emu_start_play', Icons.play_arrow_rounded, controller.openGame, main: true)
                      else ...[
                        button(controller.hasFolder ? 'change_folder' : 'choose_folder', Icons.folder_rounded,
                            _choose, main: true),
                        if (controller.hasFolder) button('rescan', Icons.refresh_rounded, _again),
                      ],
                      button('settings', Icons.tune_rounded, () => Get.toNamed('/settings')),
                    ],
                  ]);
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
