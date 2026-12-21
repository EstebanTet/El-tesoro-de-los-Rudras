import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/settings_service.dart';
import 'app_theme.dart';

/// get_storage key set once the notice has been answered.
const singleScreenNoticeKey = 'singleScreenNoticeShown';

/// True when the notice should show: one screen and not seen yet. An empty
/// display list means the platform answered nothing (tests): no notice.
bool shouldShowSingleScreenNotice(List<DisplayInfo> displays, bool seen) =>
    !seen && displays.isNotEmpty && displays.every((d) => d.isDefault);

/// On a phone with one screen, says once what works there and asks how to
/// play: upright (game on top, panel and controller below) or sideways.
Future<void> maybeShowSingleScreenNotice({GetStorage? box}) async {
  final store = box ?? GetStorage();
  final display = Get.find<DisplayBridge>();
  await display.refresh();
  final seen = store.read<bool>(singleScreenNoticeKey) ?? false;
  if (!shouldShowSingleScreenNotice(display.displays, seen)) return;
  final choice = await Get.dialog<PhoneLayout>(
    const SingleScreenNotice(),
    barrierDismissible: false,
  );
  await store.write(singleScreenNoticeKey, true);
  if (choice != null) {
    final settings = Get.find<SettingsService>();
    await settings.update(settings.config.value.copyWith(phoneLayout: choice));
  }
}

class SingleScreenNotice extends StatelessWidget {
  const SingleScreenNotice({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: Icon(Icons.smartphone_rounded, color: Snes.lavender, size: 36),
    title: Text('single_screen_title'.tr),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: SingleChildScrollView(child: Text('single_screen_body'.tr)),
    ),
    actionsOverflowButtonSpacing: 8,
    actions: [
      OutlinedButton.icon(
        onPressed: () => Get.back(result: PhoneLayout.landscape),
        icon: const Icon(Icons.stay_current_landscape_rounded),
        label: Text('phone_layout_landscape'.tr),
      ),
      FilledButton.icon(
        onPressed: () => Get.back(result: PhoneLayout.portrait),
        icon: const Icon(Icons.stay_current_portrait_rounded),
        label: Text('phone_layout_portrait'.tr),
      ),
    ],
  );
}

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
