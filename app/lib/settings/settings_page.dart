import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../i18n/app_translations.dart';
import '../ui/app_theme.dart';
import '../ui/phone_layout_choice.dart';
import 'ra_emulator_login_card.dart';
import 'ra_login.dart';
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
  _SectionDef('game', Icons.folder_rounded, _GameSettings()),
  _SectionDef('controls', Icons.gamepad_rounded, _ControlsSettings()),
  _SectionDef('bottom_screen', Icons.splitscreen_rounded, _BottomScreenCard()),
  _SectionDef('retroachievements', Icons.emoji_events_rounded, _RetroAchievementsSettings()),
  _SectionDef('about', Icons.info_rounded, _About()),
];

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
                : AppTitle('settings'.tr),
          ),
          body: phone
              ? (open ? _sectionBody(context, def, phone: true) : _phoneList())
              : _wide(context, def),
        ),
      );
    });
  }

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

/// The player's ROM, and how the game sounds while it is speeded up.
class _GameSettings extends GetView<SettingsController> {
  const _GameSettings();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Obx(() {
      final config = controller.settings.config.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(config.romTreeUri == null
              ? 'no_folder'.tr
              : 'rom_folder'.trParams({'path': config.romFolderLabel ?? config.romTreeUri!})),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: controller.pickRomFolder,
            icon: const Icon(Icons.folder),
            label: Text(config.romTreeUri == null ? 'choose_folder'.tr : 'change_folder'.tr),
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
                // Its own ink: the box would cover it.
                Material(
                  type: MaterialType.transparency,
                  child: RadioGroup<FastForwardSound>(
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
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const ShaderImport(),
        ],
      );
    });
  }
}

/// Whether the panel gets the picture filter of the game.
class _PanelFilter extends GetView<SettingsController> {
  const _PanelFilter();

  @override
  Widget build(BuildContext context) => Obx(() => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: controller.settings.config.value.shaderBottom,
        onChanged: controller.setShaderBottom,
        title: Text('shaders_bottom'.tr),
        subtitle: Text('shaders_bottom_desc'.tr),
      ));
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

/// The panel fits every screen by itself; this is for the eyes of each one.
class _PanelSize extends GetView<SettingsController> {
  const _PanelSize(this.size);
  final int size;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('panel_size'.trParams({'n': '$size'}), style: Theme.of(context).textTheme.labelLarge),
        Text('panel_size_help'.tr, style: Theme.of(context).textTheme.bodySmall),
        Slider(
          min: AppConfig.minPanelSize.toDouble(),
          max: AppConfig.maxPanelSize.toDouble(),
          divisions: (AppConfig.maxPanelSize - AppConfig.minPanelSize) ~/ 10,
          value: size.toDouble(),
          label: '$size %',
          onChanged: controller.setPanelSize,
        ),
      ]);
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
              onChanged: controller.setAutoShowBottom,
              title: Text('bottom_phone_panel'.tr),
              subtitle: Text(config.phoneLayout == PhoneLayout.portrait
                  ? 'bottom_phone_panel_desc'.tr
                  : 'bottom_phone_panel_sideways'.tr),
            ),
            const SizedBox(height: 12),
            _PanelSize(config.panelSize),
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: config.autoShowBottom,
            onChanged: controller.setAutoShowBottom,
            title: Text('auto_show_bottom'.tr),
          ),
          const _PanelFilter(),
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
          _PanelSize(config.panelSize),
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
              value: config.followGame ? SettingsController.likeTheGame : config.localeTag,
              underline: const SizedBox.shrink(),
              onChanged: (v) => v == null ? null : controller.setLocale(v),
              items: [
                DropdownMenuItem(value: SettingsController.likeTheGame, child: Text('language_game'.tr)),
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

/// Version, licence and the project this app is made from.
class _About extends GetView<SettingsController> {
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
        Text(appName, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text('about_port'.tr, style: t.bodyLarge),
        Text('about_based'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
        const SizedBox(height: 4),
        Obx(() => Text('about_version'.trParams({'version': controller.version.value ?? '…'}),
            style: t.bodyMedium?.copyWith(color: Snes.muted))),
        const SizedBox(height: 16),
        Text('about_desc'.tr, style: t.bodyMedium),
        const SizedBox(height: 16),
        _TitledCard(
          icon: Icons.link_rounded,
          title: 'about_links'.tr,
          children: [
            link(Icons.person_rounded, 'about_port'.tr, Snes.portUrl, 'GitHub: EstebanTet/El-tesoro-de-los-Rudras'),
            link(Icons.translate_rounded, 'about_translation'.tr, Snes.translationUrl, 'about_translation_desc'.tr),
            link(Icons.translate_rounded, 'about_english'.tr, Snes.englishUrl, 'about_english_desc'.tr),
            link(Icons.code_rounded, 'DSnes', Snes.repoUrl, 'about_authors'.tr),
            for (final (name, author, url) in Snes.credits)
              link(Icons.code_rounded, name, url, '$author\n${url.replaceFirst('https://', '')}'),
          ],
        ),
      ],
    );
  }
}

class _TitledCard extends StatelessWidget {
  const _TitledCard({required this.icon, required this.title, required this.children});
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
        const SizedBox(height: 16),
        Text('touch_play'.tr, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('touch_play_desc'.tr),
      ],
    );
  }
}
