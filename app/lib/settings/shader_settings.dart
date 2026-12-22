import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'settings_controller.dart';
import 'shader_catalog.dart';

/// A picture filter of the player's own; those of the app are in the game, in Options.
class ShaderImport extends StatefulWidget {
  const ShaderImport({super.key});

  @override
  State<ShaderImport> createState() => _ShaderImportState();
}

class _ShaderImportState extends State<ShaderImport> {
  final _bridge = ShaderCatalogBridge();
  final _controller = Get.find<SettingsController>();
  bool _importing = false;

  Future<void> _import() async {
    if (_importing) return;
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
      _controller.setShaderId(id);
      Get.snackbar('shaders'.tr, 'shaders_enable_desc'.tr, snackPosition: SnackPosition.BOTTOM);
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
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: Snes.panel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('shaders'.tr, style: t.titleMedium),
          const SizedBox(height: 6),
          Text('shaders_desc'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _import,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text('shaders_other'.tr),
          ),
        ],
      ),
    );
  }
}
