import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/update_service.dart';
import 'app_theme.dart';

/// Tells the user a newer release is on GitHub, and installs it from here.
Future<void> showUpdateDialog(AppRelease r) => Get.dialog(_UpdateDialog(r));

/// Checks GitHub now (Settings) and says what it found.
Future<void> checkForUpdates() async {
  final updates = Get.find<UpdateService>();
  if (updates.checking.value) return;
  switch (await updates.check()) {
    case UpdateCheck.newer:
      await showUpdateDialog(updates.available.value!);
    case UpdateCheck.upToDate:
      appSnack(
        'update_check'.tr,
        'update_up_to_date'.trParams({'version': updates.current.value ?? ''}),
        Icons.check_circle_rounded,
      );
    case UpdateCheck.failed:
      appSnack(
        'update_check'.tr,
        'update_check_failed'.tr,
        Icons.wifi_off_rounded,
      );
  }
}

/// A message in the app's purple, like its chips and selected items.
void appSnack(String title, String message, IconData icon) => Get.snackbar(
  title,
  message,
  icon: Icon(icon, color: Snes.lavender, size: 28),
  backgroundColor: Snes.light
      ? const Color(0xFFE2DEFA)
      : const Color(0xFF3B3378),
  colorText: Snes.light ? const Color(0xFF2E2570) : Snes.lavender,
  borderRadius: 16,
  margin: const EdgeInsets.all(16),
  maxWidth: 560,
);

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog(this.r);
  final AppRelease r;

  Future<void> _install() async {
    final updates = Get.find<UpdateService>();
    switch (await updates.install(r)) {
      case UpdateInstall.started:
        Get.back();
      case UpdateInstall.needsPermission:
        appSnack(
          'update_title'.tr,
          'update_permission'.tr,
          Icons.security_rounded,
        );
      case UpdateInstall.failed:
        Get.back();
        appSnack('update_title'.tr, 'update_failed'.tr, Icons.error_rounded);
        _openPage();
    }
  }

  void _openPage() => launchUrl(
    Uri.parse(r.apkUrl ?? r.url),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) {
    final updates = Get.find<UpdateService>();
    return Obx(() {
      final p = updates.progress.value;
      return AlertDialog(
        icon: Icon(Icons.system_update_rounded, size: 36, color: Snes.lavender),
        title: Text('update_title'.tr),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('update_body'.trParams({'version': r.version})),
              if (r.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: Snes.panel(color: Snes.surfaceHigh),
                    child: SingleChildScrollView(child: _Notes(r.notes)),
                  ),
                ),
              ],
              if (p != null) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: p > 0 ? p : null),
                const SizedBox(height: 6),
                Text(
                  'update_downloading'.trParams({
                    'percent': '${(p * 100).round()}',
                  }),
                  style: TextStyle(color: Snes.muted),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: p == null ? Get.back : null,
            child: Text('update_later'.tr),
          ),
          FilledButton.icon(
            autofocus: true,
            onPressed: p != null
                ? null
                : r.apkUrl == null
                ? () {
                    Get.back();
                    _openPage();
                  }
                : _install,
            icon: const Icon(Icons.download_rounded),
            label: Text(
              r.apkUrl == null ? 'update_download'.tr : 'update_install'.tr,
            ),
          ),
        ],
      );
    });
  }
}

/// Release notes as written on GitHub: "##" headings, "-" bullets (indented
/// ones nested), **bold** and `code` marks dropped.
class _Notes extends StatelessWidget {
  const _Notes(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String plain(String s) => s.replaceAll('**', '').replaceAll('`', '');
    final children = <Widget>[];
    for (final raw in text.split('\n')) {
      if (raw.trim().isEmpty) continue;
      final indent = raw.length - raw.trimLeft().length;
      final line = raw.trim();
      if (line.startsWith('#')) {
        children.add(
          Padding(
            padding: EdgeInsets.only(top: children.isEmpty ? 0 : 10, bottom: 4),
            child: Text(
              plain(line.replaceFirst(RegExp(r'^#+\s*'), '')),
              style: t.titleSmall?.copyWith(
                color: Snes.lavender,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      } else if (line.startsWith('- ')) {
        children.add(
          Padding(
            padding: EdgeInsets.only(left: indent >= 2 ? 18 : 0, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  indent >= 2 ? '◦  ' : '•  ',
                  style: t.bodyMedium?.copyWith(color: Snes.lavender),
                ),
                Expanded(
                  child: Text(plain(line.substring(2)), style: t.bodyMedium),
                ),
              ],
            ),
          ),
        );
      } else {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(plain(line), style: t.bodyMedium),
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
