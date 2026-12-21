import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../controls/controls_shortcuts.dart';
import 'cover_picker.dart';
import 'cover_service.dart';
import 'game_entry.dart';
import 'library_controller.dart';
import '../ui/app_theme.dart';

/// Main screen: grid of games with box art, search, and a settings button.
class LibraryPage extends GetView<LibraryController> {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() => controller.opening.value ? const _OpeningGame() : _library(context));
  }

  Widget _library(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        title: const AppTitle(compact: true),
        actions: [
          const KofiButton(compact: true),
          Obx(
            () => controller.hasFolder
                ? IconButton(
                    tooltip: 'rescan'.tr,
                    onPressed: controller.loading.value
                        ? null
                        : controller.rescan,
                    iconSize: 22,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.refresh),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            tooltip: 'settings'.tr,
            iconSize: 22,
            visualDensity: VisualDensity.compact,
            onPressed: () => Get.toNamed('/settings'),
            icon: const Icon(Icons.settings),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Actions(
        actions: {
          ToggleFilterIntent: CallbackAction<ToggleFilterIntent>(
            onInvoke: (_) => controller.onlyCompatible.toggle(),
          ),
        },
        child: Obx(
          () => controller.hasFolder ? const _Library() : const _EmptyState(),
        ),
      ),
    );
  }
}

class _EmptyState extends GetView<LibraryController> {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/branding/logo.png',
              width: 144,
              height: 144,
              filterQuality: FilterQuality.none,
            ),
            const SizedBox(height: 16),
            Text(
              'library_empty_title'.tr,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text('library_empty_desc'.tr, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: controller.pickFolder,
              icon: const Icon(Icons.folder),
              label: Text('choose_folder'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _Library extends GetView<LibraryController> {
  const _Library();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One compact row: the top screen is landscape, so every pixel of
        // height spent here is taken from the game grid.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 20, 8),
          child: Obx(
            () => Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: SizedBox(
                    width: 420,
                    height: 40,
                    child: TextField(
                      controller: controller.searchCtrl,
                      textInputAction: TextInputAction.search,
                      textAlignVertical: TextAlignVertical.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: Snes.text),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        prefixIcon: const Icon(Icons.search, size: 18),
                        prefixIconConstraints: const BoxConstraints(minWidth: 36),
                        hintStyle: theme.textTheme.bodySmall?.copyWith(color: Snes.muted),
                        hintText: 'search_games'.tr,
                        filled: true,
                        fillColor: Snes.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Snes.edge),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Snes.lavender, width: 2),
                        ),
                        suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        suffixIcon: controller.query.value.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'clear'.tr,
                                iconSize: 18,
                                onPressed: controller.searchCtrl.clear,
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilterChip(
                  // Same 40 px height as the search field.
                  visualDensity: const VisualDensity(horizontal: -2, vertical: 0),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: StadiumBorder(side: BorderSide(color: Snes.edge)),
                  labelStyle: theme.textTheme.bodySmall,
                  avatar: const Icon(Icons.star, color: Snes.green, size: 16),
                  label: Text('only_compatible'.tr),
                  selected: controller.onlyCompatible.value,
                  onSelected: (v) => controller.onlyCompatible.value = v,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'games_count'.trParams({
                      'shown': '${controller.visible.length}',
                      'total': '${controller.games.length}',
                      'compatible': '${controller.compatibleCount}',
                    }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
        ),
        Obx(
          () => controller.config.romFolderPath == null
              ? _Banner(text: 'folder_no_path'.tr)
              : const SizedBox.shrink(),
        ),
        Obx(
          () => controller.error.value == null
              ? const SizedBox.shrink()
              : _Banner(text: controller.error.value!.tr),
        ),
        const Expanded(child: _Grid()),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    padding: const EdgeInsets.all(12),
    decoration: Snes.panel(color: Snes.surfaceHigh, border: Snes.yellow),
    child: Text(text),
  );
}

class _Grid extends GetView<LibraryController> {
  const _Grid();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (controller.loading.value && controller.games.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      final games = controller.visible;
      if (games.isEmpty) {
        return Center(
          child: Text(
            controller.games.isEmpty
                ? 'no_games_found'.tr
                : 'no_search_results'.tr,
          ),
        );
      }
      final download = controller.config.downloadCovers;
      final launching = controller.launching.value;
      return RefreshIndicator(
        onRefresh: controller.rescan,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 20, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            // 5-6 columns on the Thor's top screen.
            maxCrossAxisExtent: 150,
            childAspectRatio: 0.82,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: games.length,
          itemBuilder: (_, i) => _GameTile(
            game: games[i],
            download: download,
            launching: launching == games[i].uri,
            // The pad starts on the first game; the focus is only drawn
            // once a key is pressed (touch hides it).
            autofocus: i == 0,
          ),
        ),
      );
    });
  }
}

/// Black screen shown while a ROM opened from another app starts.
class _OpeningGame extends StatelessWidget {
  const _OpeningGame();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Text(
          'loading_game'.tr,
          style: const TextStyle(color: Colors.white70, fontSize: 22),
        ),
      ),
    );
  }
}

class _GameTile extends GetView<LibraryController> {
  const _GameTile({
    required this.game,
    required this.download,
    required this.launching,
    this.autofocus = false,
  });

  final bool autofocus;

  final GameEntry game;
  final bool download;
  final bool launching;

  Future<void> _launch() async {
    final err = await controller.play(game);
    if (err != null) {
      Get.snackbar(
        'launch_error_title'.tr,
        err.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _showDetails(BuildContext context) {
    Get.bottomSheet(
      _GameSheet(game: game),
      isScrollControlled: true,
      // GetX makes sheets transparent by default.
      backgroundColor: Snes.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Actions(
      actions: {
        ShowDetailsIntent: CallbackAction<ShowDetailsIntent>(
          onInvoke: (_) => _showDetails(context),
        ),
      },
      child: _FocusFrame(
        child: Material(
          color: Snes.surface,
          child: InkWell(
            autofocus: autofocus,
            focusColor: Colors.transparent,
            onTap: launching ? null : _launch,
            onLongPress: () => _showDetails(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: Colors.black,
                        child: _Cover(game: game, download: download),
                      ),
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Row(
                          children: [
                            if (game.isZip) InfoTag('ZIP', Snes.muted),
                            if (game.patches.isNotEmpty)
                              const InfoTag('PATCH', Snes.purple),
                            if (game.msu1)
                              InfoTag(
                                'MSU-1',
                                game.msu1NeedsUnzip ? Snes.yellow : Snes.blue,
                              ),
                          ],
                        ),
                      ),
                      if (game.isCompatible)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Tooltip(
                            message: 'compatible_with'.trParams({
                              'name': game.profileTitle ?? '',
                            }),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Snes.green,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.star_rounded, size: 18, color: Snes.bg),
                            ),
                          ),
                        ),
                      if (launching)
                        const ColoredBox(
                          color: Colors.black54,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Text(
                    controller.nameOf(game),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.2, fontWeight: FontWeight.w500, color: Snes.text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded frame that glows lavender and grows a little when focused
/// (gamepad navigation).
class _FocusFrame extends StatefulWidget {
  const _FocusFrame({required this.child});
  final Widget child;

  @override
  State<_FocusFrame> createState() => _FocusFrameState();
}

// Trivial widget-local focus highlight: setState is fine here.
class _FocusFrameState extends State<_FocusFrame> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focused = f),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          decoration: Snes.panel(
            border: _focused ? Snes.lavender : Snes.edge,
            width: _focused ? 3 : 1,
          ).copyWith(
            boxShadow: [
              if (_focused)
                BoxShadow(color: Snes.purple.withValues(alpha: 0.45), blurRadius: 18),
            ],
          ),
          transform: _focused
              ? (Matrix4.identity()..scaleByDouble(1.03, 1.03, 1, 1))
              : Matrix4.identity(),
          transformAlignment: Alignment.center,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Snes.radius - 1),
            child: widget.child,
          ),
        ),
      );
}

/// Box art, or a placeholder while loading / when there is none.
class _Cover extends StatelessWidget {
  const _Cover({required this.game, required this.download});

  final GameEntry game;
  final bool download;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: Get.find<CoverService>().cover(game, download: download),
      builder: (_, snap) {
        final bytes = snap.data;
        if (bytes != null) {
          return Image.memory(
            bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const _Placeholder(),
          );
        }
        return const _Placeholder();
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) => Center(
        child: Image.asset(
          'assets/branding/logo.png',
          width: 72,
          height: 72,
          filterQuality: FilterQuality.none,
          opacity: const AlwaysStoppedAnimation(0.35),
        ),
      );
}

/// Long-press sheet: file details, mods, how to open it, and the RetroArch
/// core for this game.
class _GameSheet extends GetView<LibraryController> {
  const _GameSheet({required this.game});
  final GameEntry game;

  Future<void> _open(Future<String?> Function(GameEntry) open) async {
    final err = await open(game);
    if (err != null) {
      Get.snackbar('launch_error_title'.tr, err.tr, snackPosition: SnackPosition.BOTTOM);
    } else {
      Get.back();
    }
  }

  Future<void> _rename() async {
    final current = controller.nameOf(game);
    // All selected, so typing replaces the name right away.
    final ctrl = TextEditingController(text: current)
      ..selection = TextSelection(baseOffset: 0, extentOffset: current.length);
    final name = await Get.dialog<String>(AlertDialog(
      title: Text('rename_game'.tr),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (v) => Get.back(result: v),
          decoration: InputDecoration(
            labelText: 'rename_label'.tr,
            helperText: 'rename_help'.trParams({'name': game.title}),
            helperMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: 'rename_clear'.tr,
              onPressed: ctrl.clear,
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Get.back(result: game.title),
          child: Text('rename_restore'.tr),
        ),
        TextButton(onPressed: () => Get.back(), child: Text('cancel'.tr)),
        FilledButton(onPressed: () => Get.back(result: ctrl.text), child: Text('save'.tr)),
      ],
    ));
    ctrl.dispose();
    if (name != null) controller.rename(game, name);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final defaultCore = controller.config.core;
    final dsnesDefault = controller.config.emulator == Emulator.dsnes;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: Snes.edge, borderRadius: BorderRadius.circular(3)),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 150,
                      height: 130,
                      color: Snes.bg,
                      // Redrawn after a cover change (games.refresh()).
                      child: Obx(() {
                        controller.games.length;
                        return _Cover(game: game, download: false);
                      }),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 150,
                    child: TextButton.icon(
                      onPressed: () => CoverPickerDialog.show(game),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text('cover_change'.tr, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Obx(() => Text(
                                controller.nameOf(game),
                                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                              )),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'rename_game'.tr,
                          onPressed: _rename,
                          icon: const Icon(Icons.edit_rounded),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(
                        game.innerName == null ? game.fileName : '${game.fileName} → ${game.innerName}',
                        style: t.bodySmall?.copyWith(color: Snes.muted),
                      ),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: [
                        InfoTag(
                          game.isCompatible
                              ? 'compatible_with'.trParams({'name': game.profileTitle ?? ''})
                              : 'not_compatible'.tr,
                          game.isCompatible ? Snes.green : Snes.muted,
                        ),
                        if (game.patches.isNotEmpty)
                          InfoTag(
                            'mod_patch'.trParams({'files': game.patches.map((e) => '.$e').join(', ')}),
                            Snes.lavender,
                          ),
                        if (game.msu1) InfoTag('mod_msu1'.tr, Snes.lavender),
                      ]),
                      if (game.msu1NeedsUnzip) ...[
                        const SizedBox(height: 6),
                        Text('mod_msu1_zip'.tr, style: t.bodySmall?.copyWith(color: Snes.yellow)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text('open_with'.tr, style: t.titleSmall),
            const SizedBox(height: 10),
            Obx(() {
              final busy = controller.launching.value != null;
              final dsnes = _OpenButton(
                primary: dsnesDefault,
                icon: Icons.play_arrow,
                label: 'play_dsnes'.tr,
                onPressed: busy ? null : () => _open(controller.playInternal),
              );
              final ra = _OpenButton(
                primary: !dsnesDefault,
                icon: Icons.open_in_new,
                label: 'play_retroarch'.tr,
                onPressed: busy ? null : () => _open(controller.launch),
              );
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: dsnesDefault ? [dsnes, ra] : [ra, dsnes],
              );
            }),
            const SizedBox(height: 22),
            Text('game_core'.tr, style: t.titleSmall),
            Obx(() {
              final own = controller.coreOverrides[game.uri];
              return DropdownButton<String?>(
                isExpanded: true,
                value: own,
                onChanged: (v) => controller.setCore(game, v),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text('core_default'.trParams({'core': defaultCore})),
                  ),
                  for (final core in AppConfig.knownCores)
                    DropdownMenuItem(value: core, child: Text(core)),
                ],
              );
            }),
            Text('game_core_help'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
          ],
        ),
      ),
    );
  }
}

class _OpenButton extends StatelessWidget {
  const _OpenButton({
    required this.primary,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final bool primary;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => primary
      ? FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label))
      : OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));
}
