import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'settings_controller.dart';
import 'shader_catalog.dart';

/// "Sombreadores": shader presets for the built-in emulator (both screens).
class ShaderSettings extends StatefulWidget {
  const ShaderSettings({super.key});

  @override
  State<ShaderSettings> createState() => _ShaderSettingsState();
}

class _ShaderSettingsState extends State<ShaderSettings> {
  final _bridge = ShaderCatalogBridge();
  final _controller = Get.find<SettingsController>();
  ShaderCatalog _catalog = const ShaderCatalog();
  bool _loaded = false;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final catalog = await _bridge.list();
    if (!mounted) return;
    setState(() {
      _catalog = catalog;
      _loaded = true;
    });
  }

  static const _other = '__other__';

  /* Turning shaders on with nothing chosen would do nothing: start with the first of the list. */
  void _enable(bool on) {
    final first = _catalog.defaultId;
    if (on && _controller.config.shaderId == null && first != null) {
      _controller.setShaderId(first);
    } else {
      _controller.setShaderEnabled(on);
    }
  }

  Future<void> _import() async {
    _importing = true;
    try {
      final r = await _bridge.importFolder();
      if (r == null) return;
      if (r.error != null) {
        Get.snackbar(
          'shaders'.tr,
          r.error!.tr,
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      }
      var id = r.presets.first;
      if (r.presets.length > 1) {
        final picked = await _askPreset(r.presets);
        if (picked == null) {
          await _bridge.cancelImport();
          return;
        }
        id = picked;
      }
      if (!await _bridge.setCustom(id)) {
        Get.snackbar(
          'shaders'.tr,
          'shader_import_failed'.tr,
          snackPosition: SnackPosition.BOTTOM,
        );
        return;
      }
      await _reload();
      _controller.setShaderId(id);
    } finally {
      _importing = false;
    }
  }

  /* Get.dialog needs no BuildContext: the page may have been rebuilt while the file picker was open. */
  Future<String?> _askPreset(List<String> ids) => Get.dialog<String>(
    SimpleDialog(
      title: Text('shaders_pick_preset'.tr),
      children: [
        for (final id in ids)
          SimpleDialogOption(
            onPressed: () => Get.back(result: id),
            child: Text(
              id.substring(id.indexOf('/', 9) + 1).replaceAll('.slangp', ''),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('shaders_desc'.tr),
        const SizedBox(height: 4),
        Text('shaders_slang_only'.tr, style: theme.textTheme.bodySmall),
        if (_loaded && !_catalog.available)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'shaders_unavailable'.tr,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Obx(() {
          final c = _controller.settings.config.value;
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.shaderEnabled,
            onChanged: _catalog.available ? _enable : null,
            title: Text('shaders_enable'.tr),
            subtitle: Text('shaders_enable_desc'.tr),
          );
        }),
        const SizedBox(height: 16),
        Obx(() {
          final c = _controller.settings.config.value;
          final known = _catalog.items.any((e) => e.id == c.shaderId);
          /* Not recreated when the choice changes: a new widget would drop the focus, and the
             focus would fall on the left menu, which opens the section it lands on. */
          return InputDecorator(
            decoration: InputDecoration(labelText: 'shaders_choose'.tr),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: known ? c.shaderId : null,
                isExpanded: true,
                isDense: true,
                items: [
                  for (final e in _catalog.items)
                    DropdownMenuItem(value: e.id, child: Text(e.name)),
                  DropdownMenuItem(
                    value: _other,
                    child: Text('shaders_other'.tr),
                  ),
                ],
                /* Stays enabled during an import, which ignores the choice: a disabled
                   list would drop the focus as well. */
                onChanged: !_catalog.available
                    ? null
                    : (v) {
                        if (_importing) return;
                        v == _other ? _import() : _controller.setShaderId(v);
                      },
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        Obx(() {
          final c = _controller.settings.config.value;
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.shaderBottom,
            onChanged: _catalog.available ? _controller.setShaderBottom : null,
            title: Text('shaders_bottom'.tr),
            subtitle: Text('shaders_bottom_desc'.tr),
          );
        }),
        const SizedBox(height: 8),
        Text('shaders_import_help'.tr, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
