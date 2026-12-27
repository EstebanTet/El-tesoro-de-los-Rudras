import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../controls/controls_mapping.dart';
import '../controls/controls_service.dart';
import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/settings_service.dart';
import '../i18n/app_translations.dart';
import '../i18n/en_us.dart';
import 'game_entry.dart';
import 'library_bridge.dart';
import 'rom_hash_index.dart';

/// Finds the player's ROM of the game in the folder they chose, and starts it.
class LibraryController extends GetxController {
  LibraryController({this.bridge = const LibraryBridge()});

  final LibraryBridge bridge;
  final settings = Get.find<SettingsService>();
  final display = Get.find<DisplayBridge>();
  final _box = GetStorage();

  /// The game, once found: the one inside a private build, else the one in the folder.
  final game = Rxn<GameEntry>();

  /// Looking for the game; true until the first look is over.
  final loading = true.obs;
  final error = RxnString();
  final version = RxnString();
  final launching = false.obs;

  AppConfig get config => settings.config.value;
  bool get hasFolder => config.romTreeUri != null;

  @override
  void onInit() {
    super.onInit();
    bridge.listenLeftGame(leftGame);
    display.appVersion().then((v) => version.value = v);
    _load();
  }

  Future<void> _load() async {
    await _followGame();
    await scan();
    // Opening the app opens the game's title screen, unless the player has just left it.
    final place = await bridge.takeLeftFor();
    return place == null ? openGame() : leftGame(place);
  }

  bool _inSettings = false;

  /// This app's pages speak the language the game was played in.
  Future<void> _followGame() async {
    final played = await bridge.gameLanguage();
    if (played != null && played != config.gameLanguage) await settings.update(config.copyWith(gameLanguage: played));
  }

  /// The language of the game chosen on the first page, before there is a game or with one.
  String get gameLanguage => config.gameLanguage ?? (config.menuTag.startsWith('es') ? 'es' : 'en');

  Future<void> chooseLanguage(String code) async {
    await bridge.chooseLanguage(code);
    await settings.update(config.copyWith(gameLanguage: code));
  }

  static Map<String, String> _menuTexts(String tag) {
    final all = AppTranslations().keys[tag] ?? enUS;
    return {for (final k in emuMenuKeys) k: all[k]!};
  }

  /// The player left the game for [place]: `settings` or `controls`, which go back to
  /// the title screen when closed, or this app's first page.
  Future<void> leftGame(String place) async {
    await _followGame();
    if (!const ['settings', 'controls'].contains(place) || _inSettings) return;
    _inSettings = true;
    await Get.toNamed('/$place');
    _inSettings = false;
    await openGame();
  }

  /// Opens the title screen, if the game has been found.
  Future<void> openGame() async {
    final g = game.value;
    if (g == null || launching.value) return;
    final err = await playInternal(g);
    if (err != null) {
      Get.snackbar('launch_error_title'.tr, err.tr, snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// False when the player closed the picker.
  Future<bool> pickFolder() async {
    final picked = await bridge.pickFolder();
    if (picked == null) return false;
    await settings.update(config.withRomFolder(uri: picked.uri, label: picked.label));
    await scan();
    return true;
  }

  Future<void> scan() async {
    loading.value = true;
    error.value = null;
    try {
      game.value = await bridge.ownGame();
      final uri = config.romTreeUri;
      if (game.value == null && uri != null) game.value = pick(await bridge.scan(uri));
    } catch (_) {
      // Permission revoked or folder gone.
      game.value = null;
      error.value = 'library_scan_failed';
    } finally {
      loading.value = false;
    }
    hashGame();
  }

  /// The game among [found]: the first by name, so that it is always the same
  /// one (saves follow the ROM's name).
  static GameEntry? pick(List<GameEntry> found) => (found.where((g) => g.isGame).toList()
        ..sort((a, b) => a.fileName.compareTo(b.fileName)))
      .firstOrNull;

  static const _hashesKey = 'romHashes';

  /// Computes the RetroAchievements hash of the ROM (cached by URI and size)
  /// and publishes name -> hash for the bottom screen, which finds the
  /// achievements by hash before falling back to the name. Only with an account.
  Future<void> hashGame() async {
    final g = game.value;
    if (g == null || !config.hasRetroAchievements) return;
    final hit = _box.read<Map>(_hashesKey)?[g.uri];
    var md5 = hit is Map && hit['size'] == g.size ? hit['md5'] as String? : null;
    if (md5 == null) {
      try {
        md5 = await bridge.hashRom(g);
      } catch (_) {}
      if (md5 == null) return;
      await _box.write(_hashesKey, {
        g.uri: {'size': g.size, 'md5': md5},
      });
    }
    await RomHashIndex.write({for (final k in RomHashIndex.keysFor(g)) k: md5});
  }

  /// Translation keys sent to the emulator's native pause menu.
  static const emuMenuKeys = [
    'emu_menu_title', 'emu_menu_resume', 'emu_menu_save', 'emu_menu_load',
    'emu_menu_exit', 'emu_menu_reset', 'emu_reset_failed', 'emu_menu_slot',
    'emu_menu_empty', 'emu_menu_hint', 'emu_menu_quit', 'emu_quit_title',
    'emu_quit_message', 'emu_quit_cancel', 'emu_quit_confirm',
    'emu_state_saved', 'emu_state_save_failed', 'emu_state_loaded',
    'emu_state_load_failed', 'emu_menu_options', 'emu_menu_guide', 'emu_guide_failed', 'emu_float', 'emu_menu_last', 'emu_saves_title', 'emu_save_hint', 'emu_load_none', 'emu_load_hint', 'emu_replace_title',
    'emu_replace_yes', 'emu_replace_no', 'emu_quit_save', 'emu_controls_title', 'emu_controls_message', 'emu_quit_lose', 'emu_start_continue', 'emu_disk_opacity',
    'emu_menu_auto', 'emu_menu_comforts', 'emu_comforts_hint', 'emu_text_speed', 'emu_text_hint', 'emu_text_original', 'emu_text_fast', 'emu_text_very_fast', 'emu_text_at_once', 'emu_comfort_items', 'emu_comfort_mantras',
    'emu_comfort_battle', 'emu_comfort_run', 'emu_comfort_save', 'emu_comfort_foe_life', 'emu_comfort_foe_weak', 'emu_comfort_numbers',
    'emu_comfort_recap', 'emu_comfort_town', 'emu_recap_title', 'emu_recap_story', 'emu_recap_days', 'emu_recap_world', 'emu_recap_here', 'emu_recap_before', 'emu_recap_said', 'emu_recap_beasts', 'emu_recap_level', 'emu_recap_done',
    'emu_menu_savefile', 'emu_update_title', 'emu_update_new', 'emu_update_news', 'emu_update_hint', 'emu_update_auto', 'emu_update_look', 'emu_update_looking', 'emu_update_latest', 'emu_update_install', 'emu_update_downloading', 'emu_update_installing', 'emu_update_failed', 'emu_backup_password', 'emu_backup_title', 'emu_backup_hint', 'emu_backup_yes', 'emu_backup_export', 'emu_backup_auto', 'emu_backup_off',
    'emu_cloud_title', 'emu_cloud_hint', 'emu_cloud_new', 'emu_cloud_open', 'emu_cloud_here', 'emu_cloud_last', 'emu_cloud_looking', 'emu_cloud_wait', 'emu_cloud_no_wait', 'emu_cloud_sync', 'emu_cloud_auto', 'emu_cloud_stop', 'emu_cloud_before', 'emu_cloud_before_none', 'emu_cloud_before_hint', 'emu_cloud_back', 'emu_cloud_back_hint', 'emu_cloud_back_yes', 'emu_cloud_offer', 'emu_cloud_offer_hint', 'emu_cloud_take', 'emu_cloud_not_now', 'emu_cloud_both', 'emu_cloud_both_hint', 'emu_cloud_this', 'emu_cloud_level', 'emu_cloud_sent', 'emu_cloud_same', 'emu_cloud_other', 'emu_cloud_no_answer', 'emu_cloud_no_permission', 'emu_cloud_not_ours', 'emu_cloud_newer',
    'emu_savefile_rom', 'emu_savefile_hint', 'emu_savefile_export',
    'emu_savefile_import', 'emu_savefile_none', 'emu_savefile_exported',
    'emu_savefile_failed', 'emu_savefile_wrong', 'emu_savefile_empty',
    'emu_savefile_replace', 'emu_savefile_replace_hint', 'emu_savefile_yes',
    'emu_savefile_no',
    'emu_menu_speed', 'emu_menu_cheats', 'emu_cheats_hint',
    'emu_lang',
    'emu_start_new', 'emu_start_load', 'emu_load_which', 'emu_load_own', 'emu_tutorial_cloud', 'emu_start_settings', 'emu_start_heading', 'emu_start_waiting',
    'emu_music_note', 'emu_button_opacity', 'emu_plain_swap', 'emu_swipe_swaps', 'emu_menu_controls', 'emu_menu_more', 'emu_controls_hint', 'emu_pad_on', 'emu_pad_off', 'emu_tutorial_mode', 'emu_tutorial_shortcut', 'emu_shortcut', 'emu_shortcut_opacity', 'emu_load_cloud', 'emu_cloud_mine', 'emu_pad_size', 'emu_pad_small', 'emu_pad_normal', 'emu_pad_big', 'emu_pad_opacity', 'emu_swipe_zone', 'emu_swipe_narrow', 'emu_swipe_normal', 'emu_swipe_wide',
    'emu_colors_title', 'emu_colors_hint', 'emu_colors_inside', 'emu_colors_letters', 'emu_color_blue', 'emu_color_red',
    'emu_color_green', 'emu_color_violet', 'emu_color_teal', 'emu_color_brown', 'emu_color_grey', 'emu_color_black',
    'emu_color_white', 'emu_color_cream', 'emu_color_gold', 'emu_color_orange', 'emu_color_pink', 'emu_color_lime',
    'emu_color_sky',
    'emu_tutorial_again', 'emu_tutorial_title', 'emu_tutorial_close', 'emu_tutorial_next',
    'emu_tutorial_never', 'emu_tutorial_swipe', 'emu_tutorial_swap',
    'emu_tutorial_disk', 'emu_tutorial_menu', 'emu_tutorial_touch', 'emu_tutorial_pad',
    'emu_menu_picture', 'emu_picture_hint', 'emu_picture_none', 'emu_picture_wide', 'emu_picture_square', 'emu_picture_light', 'emu_picture_pixel',
    'emu_picture_crt', 'emu_picture_smooth', 'emu_picture_lcd', 'emu_picture_own',
    'ra_warn_offline', 'ra_warn_rom', 'ra_warn_server',
  ];

  /// Plays [g] in the emulator. Returns an error key, or null.
  Future<String?> playInternal(GameEntry g) async {
    if (launching.value) return null;
    launching.value = true;
    // One screen (a phone): the layout chosen for it, with the game's panel
    // under the game (portrait) or in its place (landscape).
    if (display.displays.isEmpty) await display.refresh().timeout(const Duration(seconds: 1), onTimeout: () {});
    final single = display.displays.isNotEmpty && !display.hasSecondaryDisplay;
    final layout = single ? config.phoneLayout : null;
    try {
      return await bridge.playInternal(
        g,
        errorText: 'emu_load_failed'.tr,
        showBottom: config.autoShowBottom && display.hasSecondaryDisplay,
        phoneLayout: layout?.name,
        inlinePanel: single && config.autoShowBottom,
        config: config.encode(),
        texts: _menuTexts(config.localeTag),
        textsFor: {
          if (config.followGame)
            for (final e in AppConfig.gameTags.entries) e.key: _menuTexts(e.value),
        },
        fastForwardVolume: config.fastForwardSound.volume,
        shader: config.shaderEnabled ? config.shaderId : null,
        shaderBottom: config.shaderBottom,
        keys: Get.isRegistered<ControlsService>()
            ? Get.find<ControlsService>().mapping.value.androidKeyBits()
            : ControlsMapping.defaults.androidKeyBits(),
      );
    } on PlatformException {
      return 'emu_copy_failed';
    } finally {
      launching.value = false;
    }
  }
}
