import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../bottom/top_crop_controller.dart';

/// Switches between the advanced view (top screen without the game's own
/// HUD, which is on the bottom screen) and the normal, whole picture. Shown
/// only when the bottom screen has a [TopCropController].
class CropToggle extends StatelessWidget {
  const CropToggle({super.key, this.compact = false});

  /// A small button as wide as its label, to share a row, instead of one as
  /// wide as the panel.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<TopCropController>()) return const SizedBox.shrink();
    final c = Get.find<TopCropController>();
    return Obx(
      () => SizedBox(
        width: compact ? null : double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: c.toggle,
          style: compact
              ? FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: Theme.of(context).textTheme.labelMedium,
                )
              : null,
          icon: Icon(
            c.enabled.value ? Icons.crop_free : Icons.auto_awesome,
            size: 18,
          ),
          label: Text(
            c.enabled.value ? 'view_normal'.tr : 'view_advanced'.tr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
