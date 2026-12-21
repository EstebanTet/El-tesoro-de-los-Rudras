import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/backup_bridge.dart';
import '../ui/app_theme.dart';
import '../ui/update_dialog.dart' show appSnack;

/// Export / import of a `.dsnes` backup and the automatic backup folder
/// (Settings → General). The files live outside the app, so they survive
/// uninstalling DSnes.
class BackupController extends GetxController {
  BackupController([this.bridge = const BackupBridge()]);
  final BackupBridge bridge;

  final busy = false.obs;
  final auto = const AutoBackupFolder().obs;

  @override
  void onInit() {
    super.onInit();
    refreshAuto();
  }

  Future<void> refreshAuto() async {
    try {
      auto.value = await bridge.autoFolder();
    } on BackupException {
      // No native side (tests): keep "off".
    }
  }

  static String date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  void _error(BackupException e) =>
      appSnack('backup'.tr, 'backup_error_${e.code}'.tr, Icons.error_rounded);

  Future<T?> _run<T>(Future<T> Function() work) async {
    if (busy.value) return null;
    busy.value = true;
    try {
      return await work();
    } on BackupException catch (e) {
      _error(e);
      return null;
    } finally {
      busy.value = false;
    }
  }

  Future<void> exportBackup() async {
    final password = await Get.dialog<String>(
      _PasswordDialog(
        title: 'backup_password_title'.tr,
        body: 'backup_password_desc'.tr,
        optional: true,
      ),
    );
    if (password == null) return; // cancelled
    final counts = await _run(() => bridge.export(password: password));
    if (counts == null) return;
    appSnack(
      'backup'.tr,
      'backup_exported'.trParams({
        'saves': '${counts['saves'] ?? 0}',
        'states': '${counts['states'] ?? 0}',
      }),
      Icons.check_circle_rounded,
    );
  }

  Future<void> importBackup() async {
    final uri = await _run(bridge.pickImport);
    if (uri == null) return;
    String? password;
    BackupSummary? summary;
    while (summary == null) {
      try {
        busy.value = true;
        summary = await bridge.inspect(uri, password: password);
      } on BackupException catch (e) {
        if (e.code != 'needs_password' && e.code != 'bad_password') {
          return _error(e);
        }
        if (e.code == 'bad_password') _error(e);
        busy.value = false;
        password = await Get.dialog<String>(
          _PasswordDialog(
            title: 'backup_password_enter'.tr,
            body: 'backup_password_enter_desc'.tr,
          ),
        );
        if (password == null || password.isEmpty) return;
      } finally {
        busy.value = false;
      }
    }
    final ok = await Get.dialog<bool>(_ConfirmDialog(summary));
    if (ok != true) return;
    final done = await _run(() async {
      await bridge.restore(uri, password: password);
      return true;
    });
    if (done == true) await bridge.restart();
  }

  Future<void> chooseAutoFolder() async {
    if (await _run(bridge.pickAutoFolder) == true) await refreshAuto();
  }

  Future<void> disableAuto() async {
    await _run(bridge.clearAutoFolder);
    await refreshAuto();
  }
}

class BackupSection extends StatelessWidget {
  const BackupSection({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.isRegistered<BackupController>()
        ? Get.find<BackupController>()
        : Get.put(BackupController());
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      decoration: Snes.panel(),
      child: Obx(() {
        final busy = c.busy.value;
        final auto = c.auto.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.save_rounded, color: Snes.lavender),
                const SizedBox(width: 14),
                Expanded(child: Text('backup'.tr, style: t.titleMedium)),
                if (busy)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'backup_desc'.tr,
              style: t.bodySmall?.copyWith(color: Snes.muted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: busy ? null : c.exportBackup,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text('backup_export'.tr),
                ),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : c.importBackup,
                  icon: const Icon(Icons.restore_rounded),
                  label: Text('backup_import'.tr),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'backup_not_included'.tr,
              style: t.bodySmall?.copyWith(color: Snes.muted),
            ),
            const Divider(height: 28),
            LayoutBuilder(builder: (context, box) {
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('backup_auto'.tr, style: t.titleSmall),
                  Text(
                    auto.label == null
                        ? 'backup_auto_desc'.tr
                        : 'backup_auto_folder'.trParams({
                            'folder': auto.label!,
                          }),
                    style: t.bodySmall?.copyWith(color: Snes.muted),
                  ),
                  if (auto.last != null)
                    Text(
                      'backup_auto_last'.trParams({
                        'date': BackupController.date(auto.last!),
                      }),
                      style: t.bodySmall?.copyWith(color: Snes.muted),
                    ),
                ],
              );
              final buttons = [
                if (auto.uri != null)
                  TextButton(
                    onPressed: busy ? null : c.disableAuto,
                    child: Text('backup_auto_disable'.tr),
                  ),
                FilledButton.tonal(
                  onPressed: busy ? null : c.chooseAutoFolder,
                  child: Text(
                    auto.uri == null
                        ? 'backup_auto_choose'.tr
                        : 'backup_auto_change'.tr,
                  ),
                ),
              ];
              final icon = Icon(Icons.autorenew_rounded, color: Snes.lavender);
              // Narrow screen: buttons under the text, which keeps its width.
              if (box.maxWidth < narrowSettingsWidth) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          info,
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: buttons,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  icon,
                  const SizedBox(width: 14),
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  ...buttons,
                ],
              );
            }),
          ],
        );
      }),
    );
  }
}

/// Asks for a password; pops it ('' when [optional] and left empty), or null.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.body,
    this.optional = false,
  });
  final String title;
  final String body;
  final bool optional;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctrl = TextEditingController();
  bool _visible = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.body),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            obscureText: !_visible,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: widget.optional
                  ? 'backup_password'.tr
                  : 'backup_password_required'.tr,
              suffixIcon: IconButton(
                onPressed: () => setState(() => _visible = !_visible),
                icon: Icon(
                  _visible
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                ),
              ),
            ),
            onSubmitted: (_) => Get.back(result: _ctrl.text),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Get.back(), child: Text('backup_cancel'.tr)),
      FilledButton(
        onPressed: () => Get.back(result: _ctrl.text),
        child: Text('backup_continue'.tr),
      ),
    ],
  );
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog(this.s);
  final BackupSummary s;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('backup_confirm_title'.tr),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'backup_confirm_body'.trParams({
              'version': s.appVersion.isEmpty ? '?' : s.appVersion,
              'date': s.created == null
                  ? '?'
                  : BackupController.date(s.created!),
              'saves': '${s.saves}',
              'states': '${s.states}',
            }),
          ),
          const SizedBox(height: 10),
          Text('backup_confirm_replace'.tr),
          const SizedBox(height: 10),
          Text(
            'backup_not_included'.tr,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Snes.muted),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Get.back(result: false),
        child: Text('backup_cancel'.tr),
      ),
      FilledButton(
        onPressed: () => Get.back(result: true),
        child: Text('backup_restore'.tr),
      ),
    ],
  );
}
