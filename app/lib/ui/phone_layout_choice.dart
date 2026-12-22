import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/settings_service.dart';
import 'app_theme.dart';

/// Settings → General: how a phone with one screen shows a game. On a
/// dual-screen handheld it stays visible but disabled, and says why.
class PhoneLayoutChoice extends StatelessWidget {
  const PhoneLayoutChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<SettingsService>();
    final display = Get.find<DisplayBridge>();
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: Snes.panel(),
      child: Obx(() {
        final enabled =
            display.displays.isNotEmpty && !display.hasSecondaryDisplay;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.screen_rotation_rounded,
                  color: enabled ? Snes.lavender : Snes.muted,
                ),
                const SizedBox(width: 14),
                Expanded(child: Text('phone_layout'.tr, style: t.titleMedium)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              enabled ? 'phone_layout_desc'.tr : 'phone_layout_dual'.tr,
              style: t.bodySmall?.copyWith(color: Snes.muted),
            ),
            RadioGroup<PhoneLayout>(
              groupValue: settings.config.value.phoneLayout,
              onChanged: (v) {
                if (v != null && enabled) {
                  settings.update(
                    settings.config.value.copyWith(phoneLayout: v),
                  );
                }
              },
              child: Column(
                children: [
                  for (final v in PhoneLayout.values)
                    RadioListTile<PhoneLayout>(
                      contentPadding: EdgeInsets.zero,
                      enabled: enabled,
                      value: v,
                      title: Text('phone_layout_${v.name}'.tr),
                      subtitle: Text('phone_layout_${v.name}_desc'.tr),
                    ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
