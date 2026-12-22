import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/status_text.dart';
import '../core/update_service.dart';
import '../i18n/app_translations.dart';
import '../library/library_controller.dart';
import '../ui/app_theme.dart';
import '../ui/single_screen_notice.dart';
import '../ui/update_dialog.dart';
import 'games_sections.dart';
import 'ra_emulator_login_card.dart';
import 'ra_login.dart';
import 'backup_section.dart';
import 'settings_controller.dart';
import 'shader_settings.dart';

/// One entry of the left menu.
class _SectionDef {
  const _SectionDef(this.titleKey, this.icon, this.child);
  final String titleKey;
  final IconData icon;
  final Widget child;
}

const _sections = <_SectionDef>[
  _SectionDef('general', Icons.tune_rounded, _SettingsForm()),
  _SectionDef('emulator', Icons.sports_esports_rounded, _EmulatorSettings()),
  _SectionDef('library', Icons.folder_rounded, _LibrarySettings()),
  _SectionDef('supported_games', Icons.star_rounded, SupportedGamesSection()),
  _SectionDef('request_game', Icons.add_circle_rounded, RequestGameSection()),
  _SectionDef('controls', Icons.gamepad_rounded, _ControlsSettings()),
  _SectionDef('bottom_screen', Icons.splitscreen_rounded, _BottomScreenCard()),
  _SectionDef('retroachievements', Icons.emoji_events_rounded, _RetroAchievementsSettings()),
  _SectionDef('retroarch', Icons.videogame_asset_rounded, _RetroArchSettings()),
  _SectionDef('graphics', Icons.auto_awesome_rounded, _GraphicsGuide()),
  _SectionDef('dev_viewer', Icons.code_rounded, _DevSettings()),
  _SectionDef('credits', Icons.favorite_rounded, _Credits()),
  _SectionDef('about', Icons.info_rounded, _About()),
];

/// Text fields with their Save button: the button goes under the fields
/// when they would be too narrow to read beside it.
Widget _fieldsAndSave(List<Widget> fields, Widget save) =>
    LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 420) {
        return Row(children: [...fields, const SizedBox(width: 12), save]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: fields),
          const SizedBox(height: 10),
          save,
        ],
      );
    });

/// Width (logical px) under which Settings works like a phone's: a list of
/// sections, each opening full width.
const double settingsListWidth = 600;

/// Settings: section menu on the left, the chosen section on the right. On a
/// phone held upright, a list of sections where each one opens full width.
class SettingsPage extends GetView<SettingsController> {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < settingsListWidth;
    return Obx(() {
      final open = phone && controller.sectionOpen.value;
      final def = _sections[controller.section.value];
      return PopScope(
        // Back from a section goes to the list, not out of Settings.
        canPop: !open,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.sectionOpen.value = false;
        },
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: 52,
            leading: open
                ? BackButton(onPressed: () => controller.sectionOpen.value = false)
                : null,
            // A section opened on a phone: its name alone, which fits.
            title: open
                ? Text(def.titleKey.tr,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge)
                : AppTitle(subtitle: 'settings'.tr),
            actions: phone
                ? [
                    if (_fromGame)
                      IconButton(
                        tooltip: 'library'.tr,
                        onPressed: Get.find<LibraryController>().showLibrary,
                        icon: const Icon(Icons.folder_rounded),
                      ),
                    IconButton(
                      tooltip: 'kofi_tooltip'.tr,
                      onPressed: Snes.openKofi,
                      icon: const Icon(Icons.coffee_rounded),
                    ),
                    const SizedBox(width: 4),
                  ]
                : [
                    if (_fromGame)
                      TextButton.icon(
                        onPressed: Get.find<LibraryController>().showLibrary,
                        icon: const Icon(Icons.folder_rounded),
                        label: Text('library'.tr),
                      ),
                    const KofiButton(),
                    const SizedBox(width: 12),
                  ],
          ),
          body: phone
              ? (open ? _sectionBody(context, def, phone: true) : _phoneList())
              : _wide(context, def),
        ),
      );
    });
  }

  /// Opened from the title screen: Back returns there, so the library has its own button.
  bool get _fromGame =>
      Get.isRegistered<LibraryController>() && Get.find<LibraryController>().backToGame.value;

  /// Phone: every section as a full-width row.
  Widget _phoneList() => FocusTraversalGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
          children: [
            for (var i = 0; i < _sections.length; i++)
              _NavItem(
                def: _sections[i],
                selected: false,
                autofocus: i == controller.section.value,
                selectOnFocus: false,
                onSelect: () {
                  controller.section.value = i;
                  controller.sectionOpen.value = true;
                },
              ),
          ],
        ),
      );

  Widget _sectionBody(BuildContext context, _SectionDef def, {required bool phone}) =>
      FocusTraversalGroup(
        child: SingleChildScrollView(
          key: ValueKey(def.titleKey),
          padding: phone
              ? const EdgeInsets.fromLTRB(16, 8, 16, 28)
              : const EdgeInsets.fromLTRB(28, 12, 28, 28),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // On a phone the section's name is in the app bar.
                  if (!phone) ...[
                    Text(def.titleKey.tr,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(color: Snes.lavender)),
                    const SizedBox(height: 16),
                  ],
                  def.child,
                ],
              ),
            ),
          ),
        ),
      );

  /// Wide screens: the menu on the left, icons only when narrow.
  Widget _wide(BuildContext context, _SectionDef def) =>
      LayoutBuilder(builder: (context, box) {
        final compact = box.maxWidth < 700;
        final selected = controller.section.value;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: compact ? 68 : 280,
              child: FocusTraversalGroup(
                child: ListView(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(6, 4, 6, 16)
                      : const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  children: [
                    for (var i = 0; i < _sections.length; i++)
                      _NavItem(
                        def: _sections[i],
                        selected: i == selected,
                        autofocus: i == 0,
                        compact: compact,
                        onSelect: () => controller.section.value = i,
                      ),
                  ],
                ),
              ),
            ),
            VerticalDivider(width: 1, color: Snes.edge),
            Expanded(child: _sectionBody(context, def, phone: false)),
          ],
        );
      });
}

/// Left menu row. Focusing it with the pad also shows its section.
class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.def,
    required this.selected,
    required this.onSelect,
    this.autofocus = false,
    this.compact = false,
    this.selectOnFocus = true,
  });

  /// Focusing the row with the pad also shows its section (not in the
  /// phone list, where a section opens over the list).
  final bool selectOnFocus;

  final _SectionDef def;
  final bool selected;
  final bool autofocus;

  /// Icon only, with the name as a tooltip.
  final bool compact;
  final VoidCallback onSelect;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _NavItem(:def, :selected, :autofocus, :compact, :selectOnFocus, :onSelect) = widget;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? Snes.purple.withValues(alpha: 0.22) : Colors.transparent,
        borderRadius: BorderRadius.circular(Snes.radius),
        child: InkWell(
          autofocus: autofocus,
          borderRadius: BorderRadius.circular(Snes.radius),
          onTap: () {
            // Take the focus too: the section shown before goes away with the
            // control that had it, and the focus would fall on the first row,
            // which would open its section instead of this one.
            if (selectOnFocus) _focus.requestFocus();
            onSelect();
          },
          focusNode: _focus,
          onFocusChange: (f) {
            if (f && !selected && selectOnFocus) onSelect();
          },
          child: compact
              ? Tooltip(
                  message: def.titleKey.tr,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Icon(def.icon,
                        size: 24, color: selected ? Snes.lavender : Snes.muted),
                  ),
                )
              : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Icon(def.icon,
                  size: 22,
                  color: selected || !selectOnFocus ? Snes.lavender : Snes.muted),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  def.titleKey.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall?.copyWith(
                    color: selected || !selectOnFocus ? Snes.text : Snes.muted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (!selectOnFocus)
                Icon(Icons.chevron_right_rounded, color: Snes.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Which emulator a tap on a game uses.
class _EmulatorSettings extends GetView<SettingsController> {
  const _EmulatorSettings();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Obx(() {
      final config = controller.settings.config.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RadioGroup<Emulator>(
            groupValue: config.emulator,
            onChanged: (e) {
              if (e != null) controller.setEmulator(e);
            },
            child: Column(
              children: [
                for (final e in Emulator.values)
                  RadioListTile<Emulator>(
                    contentPadding: EdgeInsets.zero,
                    value: e,
                    title: Text('emulator_${e.name}'.tr),
                    subtitle: Text('emulator_${e.name}_desc'.tr),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            decoration: Snes.panel(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.fast_forward_rounded, color: Snes.lavender),
                  const SizedBox(width: 14),
                  Expanded(child: Text('ff_sound'.tr, style: t.titleMedium)),
                ]),
                const SizedBox(height: 6),
                Text('ff_sound_desc'.tr,
                    style: t.bodySmall?.copyWith(color: Snes.muted)),
                RadioGroup<FastForwardSound>(
                  groupValue: config.fastForwardSound,
                  onChanged: (v) {
                    if (v != null) controller.setFastForwardSound(v);
                  },
                  child: Column(
                    children: [
                      for (final v in FastForwardSound.values)
                        RadioListTile<FastForwardSound>(
                          contentPadding: EdgeInsets.zero,
                          value: v,
                          title: Text('ff_sound_${v.name}'.tr),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _ConnectionStatus extends GetView<SettingsController> {
  const _ConnectionStatus();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final v = controller.version.value;
      final s = controller.status.value;
      final ok = v != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(ok ? Icons.link : Icons.link_off,
                color: ok ? Colors.greenAccent : Colors.redAccent),
            const SizedBox(width: 8),
            Expanded(child: Text(connectionLabel(version: v, status: s))),
          ]),
          const SizedBox(height: 8),
          if (ok) ...[
            Text('retroarch_version'.trParams({'version': v})),
            if (s.hasContent) ...[
              Text('game_name'.trParams({'name': s.gameName ?? 'unknown'.tr})),
              Text('system_name'.trParams({'name': s.system ?? 'unknown'.tr})),
              Text('crc32_value'
                  .trParams({'crc': s.crc32Hex ?? 'not_reported'.tr})),
            ],
          ] else
            Text('connection_help'.tr,
                style: Theme.of(context).textTheme.bodySmall),
        ],
      );
    });
  }
}

String _displayDetails(DisplayInfo x) {
  final parts = [
    'display_info'.trParams({
      'id': '${x.id}',
      'width': '${x.width}',
      'height': '${x.height}',
      'rate': x.refreshRate.toStringAsFixed(0),
    }),
    if (x.isDefault) 'display_main'.tr,
    if (x.isPresentation) 'display_presentation'.tr,
  ];
  return parts.join(' · ');
}

class _BottomScreenCard extends GetView<SettingsController> {
  const _BottomScreenCard();

  @override
  Widget build(BuildContext context) {
    final d = controller.display;
    return Obx(() {
      final mode = controller.settings.config.value.displayMode;
      final needsPermission =
          mode == DisplayMode.service && !d.canDrawOverlays.value;
      final secondary = d.displays.where((x) => !x.isDefault).toList();
      final panelId = controller.settings.config.value.panelDisplayId;
      final config = controller.settings.config.value;
      // A phone with one screen: no second display to manage. The panel goes
      // under the game when played upright.
      if (d.displays.isNotEmpty && secondary.isEmpty) {
        final t = Theme.of(context).textTheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('bottom_phone'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: config.autoShowBottom,
              onChanged: config.phoneLayout == PhoneLayout.portrait
                  ? controller.setAutoShowBottom
                  : null,
              title: Text('bottom_phone_panel'.tr),
              subtitle: Text(config.phoneLayout == PhoneLayout.portrait
                  ? 'bottom_phone_panel_desc'.tr
                  : 'bottom_phone_panel_sideways'.tr),
            ),
            const SizedBox(height: 12),
            Text('poll_rate'.trParams({'hz': '${config.pollHz}'}),
                style: t.labelLarge),
            Slider(
              min: AppConfig.minPollHz.toDouble(),
              max: AppConfig.maxPollHz.toDouble(),
              divisions: AppConfig.maxPollHz - AppConfig.minPollHz,
              value: config.pollHz.toDouble(),
              label: '${config.pollHz}',
              onChanged: controller.setPollHz,
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.bottomShowing.value ? 'bottom_visible'.tr : 'bottom_hidden'.tr),
          const SizedBox(height: 8),
          if (secondary.isEmpty)
            Text('no_secondary_display'.tr,
                style: const TextStyle(color: Colors.orangeAccent))
          else ...[
            Text('panel_display'.tr,
                style: Theme.of(context).textTheme.labelLarge),
            Text('panel_display_help'.tr,
                style: Theme.of(context).textTheme.bodySmall),
            RadioGroup<int>(
              groupValue: panelId,
              onChanged: (id) =>
                  id == null ? null : controller.setPanelDisplay(id),
              child: Column(children: [
                RadioListTile<int>(
                  value: AppConfig.autoPanelDisplay,
                  title: Text('panel_display_auto'.tr),
                ),
                // Every display Android reports, so a screenshot of this
                // list tells how an unknown device numbers its screens.
                for (final x in d.displays)
                  RadioListTile<int>(
                    value: x.id,
                    title: Text(x.name),
                    subtitle: Text(_displayDetails(x)),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          Text('display_mode'.tr, style: Theme.of(context).textTheme.labelLarge),
          RadioGroup<DisplayMode>(
            groupValue: mode,
            onChanged: (m) => m == null ? null : controller.setDisplayMode(m),
            child: Column(children: [
              RadioListTile<DisplayMode>(
                value: DisplayMode.service,
                title: Text('mode_service'.tr),
                subtitle: Text('mode_service_desc'.tr),
              ),
              RadioListTile<DisplayMode>(
                value: DisplayMode.activity,
                title: Text('mode_activity'.tr),
                subtitle: Text('mode_activity_desc'.tr),
              ),
            ]),
          ),
          if (needsPermission) ...[
            Text('overlay_permission_needed'.tr,
                style: const TextStyle(color: Colors.orangeAccent)),
            TextButton(
              onPressed: d.requestOverlayPermission,
              child: Text('grant_permission'.tr),
            ),
          ],
          Text('poll_rate'.trParams({'hz': '${controller.settings.config.value.pollHz}'}),
              style: Theme.of(context).textTheme.labelLarge),
          Slider(
            min: AppConfig.minPollHz.toDouble(),
            max: AppConfig.maxPollHz.toDouble(),
            divisions: AppConfig.maxPollHz - AppConfig.minPollHz,
            value: controller.settings.config.value.pollHz.toDouble(),
            label: '${controller.settings.config.value.pollHz}',
            onChanged: controller.setPollHz,
          ),
          if (d.lastError.value != null)
            Text('bottom_error'.trParams({'error': d.lastError.value!.tr}),
                style: const TextStyle(color: Colors.redAccent)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: needsPermission ? null : controller.toggleBottom,
            icon: Icon(d.bottomShowing.value
                ? Icons.visibility_off
                : Icons.visibility),
            label: Text(
                d.bottomShowing.value ? 'hide_bottom'.tr : 'show_bottom'.tr),
          ),
        ],
      );
    });
  }
}

class _SettingsForm extends GetView<SettingsController> {
  const _SettingsForm();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller.settings.config.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Appearance(config: c),
          const SizedBox(height: 16),
          const PhoneLayoutChoice(),
          const SizedBox(height: 16),
          const BackupSection(),
        ],
      );
    });
  }
}

/// RetroArch's network commands address (RetroArch mode only) and what it
/// reports, in the RetroArch section.
class _RetroArchConnection extends GetView<SettingsController> {
  const _RetroArchConnection();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final err = controller.formError.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('connection'.tr, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('connection_desc'.tr, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          _fieldsAndSave([
            Expanded(
              flex: 3,
              child: TextField(
                controller: controller.hostCtrl,
                decoration: InputDecoration(labelText: 'host'.tr),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                controller: controller.portCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'port'.tr),
              ),
            ),
          ], FilledButton.tonal(
              onPressed: controller.saveConnection, child: Text('save'.tr))),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(err.tr, style: const TextStyle(color: Colors.redAccent)),
            ),
          const SizedBox(height: 12),
          const _ConnectionStatus(),
        ],
      );
    });
  }
}

/// Language and dark / light colours, first in General.
class _Appearance extends GetView<SettingsController> {
  const _Appearance({required this.config});
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // On a narrow screen (a phone held upright) the control goes under its
    // label, or it squeezes the label into one letter per line.
    Widget row(IconData icon, String label, Widget control) => LayoutBuilder(
          builder: (context, box) {
            final head = Row(children: [
              Icon(icon, color: Snes.lavender),
              const SizedBox(width: 14),
              Expanded(child: Text(label, style: t.titleSmall)),
              if (box.maxWidth >= narrowSettingsWidth) control,
            ]);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: box.maxWidth >= narrowSettingsWidth
                  ? head
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        head,
                        Padding(
                          padding: const EdgeInsets.only(left: 38, top: 8),
                          child: control,
                        ),
                      ],
                    ),
            );
          },
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: Snes.panel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('appearance'.tr, style: t.titleMedium),
          const SizedBox(height: 6),
          row(
            Icons.translate_rounded,
            'language'.tr,
            DropdownButton<String>(
              value: config.localeTag,
              underline: const SizedBox.shrink(),
              onChanged: (v) => v == null ? null : controller.setLocale(v),
              items: [
                for (final l in AppLocales.supported)
                  DropdownMenuItem(
                    value: AppLocales.tagOf(l),
                    child: Text(AppLocales.nameKeys[AppLocales.tagOf(l)]!.tr),
                  ),
              ],
            ),
          ),
          row(
            Icons.contrast_rounded,
            'theme'.tr,
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.dark_mode_rounded),
                    label: Text('theme_dark'.tr)),
                ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.light_mode_rounded),
                    label: Text('theme_light'.tr)),
              ],
              selected: {config.lightTheme},
              onSelectionChanged: (v) => controller.setLightTheme(v.first),
            ),
          ),
        ],
      ),
    );
  }
}

class _DevSettings extends GetView<SettingsController> {
  const _DevSettings();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Obx(() {
      final c = controller.settings.config.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('dev_intro'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
          const SizedBox(height: 16),
          _DevCard(
            icon: Icons.memory_rounded,
            title: 'dev_ram_viewer'.tr,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: c.devMode,
                onChanged: controller.setDevMode,
                title: Text('dev_mode'.tr),
                subtitle: Text('dev_mode_desc'.tr),
              ),
              const SizedBox(height: 8),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: c.devMode ? 1 : 0.4,
                child: IgnorePointer(
                  ignoring: !c.devMode,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('dev_hex_range'.tr, style: t.titleSmall),
                      const SizedBox(height: 4),
                      Text('dev_hex_range_desc'.tr,
                          style: t.bodySmall?.copyWith(color: Snes.muted)),
                      const SizedBox(height: 14),
                      _fieldsAndSave([
                        Expanded(
                          child: TextField(
                            controller: controller.hexStartCtrl,
                            decoration: InputDecoration(
                              labelText: 'hex_start'.tr,
                              prefixText: '\$',
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: controller.hexLengthCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'hex_length'.tr,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ], FilledButton.tonalIcon(
                        onPressed: controller.saveHexRange,
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: Text('save'.tr),
                      )),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DevCard(
            icon: Icons.speed_rounded,
            title: 'emulator'.tr,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: c.showEmuStats,
                onChanged: controller.setShowEmuStats,
                title: Text('emu_stats'.tr),
                subtitle: Text('emu_stats_desc'.tr),
              ),
            ],
          ),
        ],
      );
    });
  }
}

/// Titled group of developer options.
/// Author, website, source code and donations.
class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget link(IconData icon, String title, String url, String label) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: Snes.lavender),
          title: Text(title),
          subtitle: Text(label, style: t.bodySmall?.copyWith(color: Snes.muted)),
          trailing: const Icon(Icons.open_in_new_rounded, size: 20),
          onTap: () => Snes.open(url),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const ButtonDots(size: 14),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(appName, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text('about_by'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Text('about_desc'.tr, style: t.bodyMedium),
        const SizedBox(height: 16),
        const _UpdateCard(),
        const SizedBox(height: 16),
        _DevCard(
          icon: Icons.link_rounded,
          title: 'about_links'.tr,
          children: [
            link(Icons.language_rounded, 'about_website'.tr, Snes.websiteUrl, 'sebappz.com'),
            link(Icons.code_rounded, 'about_source'.tr, Snes.repoUrl, 'github.com/zhelon/DSnes'),
            link(Icons.coffee_rounded, 'about_kofi'.tr, Snes.kofiUrl, 'ko-fi.com/sebappz'),
          ],
        ),
      ],
    );
  }
}

/// People who contributed code to DSnes, with their GitHub page.
class _Credits extends StatelessWidget {
  const _Credits();

  /// Name, GitHub user and the key of what they did.
  static const _contributors = [
    ('Helder Reis', 'btd1337', 'credits_btd1337'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DevCard(
          icon: Icons.code_rounded,
          title: 'credits_developer'.tr,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.person_rounded, color: Snes.lavender),
              title: const Text('zhelon - TuGordoBello (Sebappz)'),
              subtitle: Text('${'credits_developer_desc'.tr}\nsebappz.com',
                  style: t.bodySmall?.copyWith(color: Snes.muted)),
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
              onTap: () => Snes.open(Snes.websiteUrl),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('credits_desc'.tr, style: t.bodyMedium),
        const SizedBox(height: 16),
        _DevCard(
          icon: Icons.groups_rounded,
          title: 'credits_contributors'.tr,
          children: [
            for (final (name, user, work) in _contributors)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.person_rounded, color: Snes.lavender),
                title: Text('$name (@$user)'),
                subtitle: Text('${work.tr}\ngithub.com/$user',
                    style: t.bodySmall?.copyWith(color: Snes.muted)),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => Snes.open('https://github.com/$user'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Installed version and a manual check for a newer release.
class _UpdateCard extends StatelessWidget {
  const _UpdateCard();

  @override
  Widget build(BuildContext context) {
    final updates = Get.find<UpdateService>();
    return _DevCard(
      icon: UpdateService.enabled ? Icons.system_update_rounded : Icons.info_outline_rounded,
      title: (UpdateService.enabled ? 'update_check' : 'app_version').tr,
      children: [
        Obx(() => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('update_version'.trParams({'version': updates.current.value ?? '…'})),
              // App-store builds have no update check: the store updates DSnes.
              trailing: !UpdateService.enabled
                  ? null
                  : updates.checking.value
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : FilledButton.tonalIcon(
                          onPressed: checkForUpdates,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text('update_check'.tr),
                        ),
            )),
      ],
    );
  }
}

class _DevCard extends StatelessWidget {
  const _DevCard({required this.icon, required this.title, required this.children});
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        decoration: Snes.panel(color: Snes.surface),
        // Rows draw their focus and touch effects on the nearest Material,
        // which the panel's colour would hide.
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, color: Snes.lavender, size: 22),
                const SizedBox(width: 10),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ]),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      );
}

class _LibrarySettings extends GetView<SettingsController> {
  const _LibrarySettings();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller.settings.config.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.romTreeUri == null
              ? 'no_folder'.tr
              : 'rom_folder'.trParams({
                  'path': c.romFolderPath ?? c.romFolderLabel ?? c.romTreeUri!,
                })),
          if (c.romTreeUri != null && c.romFolderPath == null)
            Text('folder_no_path'.tr,
                style: const TextStyle(color: Colors.orangeAccent)),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: controller.pickRomFolder,
            icon: const Icon(Icons.folder),
            label: Text(c.romTreeUri == null ? 'choose_folder'.tr : 'change_folder'.tr),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.downloadCovers,
            onChanged: controller.setDownloadCovers,
            title: Text('download_covers'.tr),
            subtitle: Text('download_covers_desc'.tr),
          ),
        ],
      );
    });
  }
}

class _RetroArchSettings extends GetView<SettingsController> {
  const _RetroArchSettings();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller.settings.config.value;
      final installs = controller.retroArchInstalls;
      final selected = installs.any((i) => i.package == c.retroarchPackage)
          ? c.retroarchPackage
          : (installs.isEmpty ? null : installs.first.package);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (installs.isEmpty)
            Text('retroarch_not_installed'.tr,
                style: const TextStyle(color: Colors.orangeAccent))
          else
            Row(children: [
              Text('retroarch_build'.tr),
              const SizedBox(width: 16),
              DropdownButton<String>(
                value: selected,
                onChanged: (v) => v == null ? null : controller.setRetroArchPackage(v),
                items: [
                  for (final i in installs)
                    DropdownMenuItem(value: i.package, child: Text(i.package)),
                ],
              ),
            ]),
          Row(children: [
            Text('core'.tr),
            const SizedBox(width: 16),
            DropdownButton<String>(
              value: AppConfig.knownCores.contains(c.core) ? c.core : null,
              onChanged: (v) => v == null ? null : controller.setCore(v),
              items: [
                for (final core in AppConfig.knownCores)
                  DropdownMenuItem(value: core, child: Text(core)),
              ],
            ),
          ]),
          _fieldsAndSave([
            Expanded(
              child: TextField(
                controller: controller.corePathCtrl,
                decoration: InputDecoration(
                  labelText: 'core_path'.tr,
                  helperText: 'core_path_help'.tr,
                  helperMaxLines: 2,
                ),
              ),
            ),
          ], FilledButton.tonal(
              onPressed: controller.saveCorePath, child: Text('save'.tr))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.autoShowBottom,
            onChanged: controller.setAutoShowBottom,
            title: Text('auto_show_bottom'.tr),
          ),
          const SizedBox(height: 20),
          const _RetroArchConnection(),
        ],
      );
    });
  }
}

class _RetroAchievementsSettings extends GetView<SettingsController> {
  const _RetroAchievementsSettings();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ra_intro'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        const SizedBox(height: 16),
        Obx(() {
          if (controller.raChecking.value) return const RaCheckingCard();
          final p = controller.raProfile.value;
          if (p != null && controller.settings.config.value.hasRetroAchievements) {
            return RaAccountCard(profile: p);
          }
          return const RaLoginForm();
        }),
        Obx(() {
          final authenticated =
              controller.raProfile.value != null && controller.settings.config.value.hasRetroAchievements;
          if (controller.raChecking.value || !authenticated || !controller.emulatorLogin.loginPending) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: RaEmulatorLoginCard(login: controller.emulatorLogin),
          );
        }),
        const SizedBox(height: 16),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: Icon(Icons.help_outline_rounded, color: Snes.lavender),
            title: Text('ra_how_to_earn'.tr, style: t.titleSmall),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedAlignment: Alignment.topLeft,
            children: [
              Text('ra_retroarch_steps'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

class _GraphicsGuide extends StatelessWidget {
  const _GraphicsGuide();

  static const _tips = [
    ('gfx_shaders_title', 'gfx_shaders_body'),
    ('gfx_integer_title', 'gfx_integer_body'),
    ('gfx_hd_title', 'gfx_hd_body'),
    ('gfx_patches_title', 'gfx_patches_body'),
    ('gfx_msu_title', 'gfx_msu_body'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('gfx_dsnes_title'.tr, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('shaders'.tr, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        const ShaderSettings(),
        const Divider(height: 32),
        Text('gfx_retroarch_title'.tr, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('gfx_intro'.tr),
        for (final (title, body) in _tips)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(title.tr),
            children: [Text(body.tr)],
          ),
      ],
    );
  }
}

class _ControlsSettings extends GetView<SettingsController> {
  const _ControlsSettings();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('controls_settings_desc'.tr),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => Get.toNamed('/controls'),
          icon: const Icon(Icons.sports_esports),
          label: Text('controls_open'.tr),
        ),
        const SizedBox(height: 8),
        Text('controls_retroarch_guide'.tr, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Obx(() {
          if (!controller.onPhone) return const SizedBox.shrink();
          final custom = controller.settings.config.value.portraitGameTop != null ||
              controller.settings.config.value.portraitPadTop != null;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.open_with_rounded),
            title: Text('touch_layout'.tr),
            subtitle: Text('touch_layout_desc'.tr +
                (custom ? '\n${'touch_layout_custom'.tr}' : '')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Get.toNamed('/controls/layout'),
          );
        }),
        Obx(() => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: controller.settings.config.value.touchDiagonals,
              onChanged: controller.setTouchDiagonals,
              title: Text('touch_diagonals'.tr),
              subtitle: Text('touch_diagonals_desc'.tr),
            )),
      ],
    );
  }
}
