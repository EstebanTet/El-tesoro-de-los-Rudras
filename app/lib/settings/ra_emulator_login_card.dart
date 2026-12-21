import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'ra_emulator_login_controller.dart';

/// Sign-in of the built-in emulator: user and password when signed out,
/// the user and a sign-out button when signed in.
class RaEmulatorLoginCard extends StatefulWidget {
  const RaEmulatorLoginCard({super.key, required this.login});

  final RaEmulatorLoginController login;

  @override
  State<RaEmulatorLoginCard> createState() => _RaEmulatorLoginCardState();
}

class _RaEmulatorLoginCardState extends State<RaEmulatorLoginCard> {
  RaEmulatorLoginController get login => widget.login;

  /* A field that disappears with the keyboard open (a tab change, the game ending) loses its
     focus without telling the controller, so the window is released here. */
  @override
  void dispose() {
    login.releaseWindowFocus();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: Snes.panel(color: Snes.surface),
      child: Obx(() {
        final s = login.status.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ra_emu_title'.tr, style: t.titleSmall),
            const SizedBox(height: 4),
            Text(
              'ra_emu_intro'.tr,
              style: t.bodySmall?.copyWith(color: Snes.muted),
            ),
            const SizedBox(height: 14),
            if (s.loggedIn)
              ..._connected(context, s.user)
            else
              ..._form(context),
          ],
        );
      }),
    );
  }

  List<Widget> _connected(BuildContext context, String? user) => [
    Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: Snes.green),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'ra_emu_connected'.trParams({'user': user ?? ''}),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    TextButton.icon(
      onPressed: login.logout,
      icon: const Icon(Icons.logout_rounded, size: 18),
      label: Text('ra_emu_sign_out'.tr),
    ),
  ];

  List<Widget> _form(BuildContext context) => [
    TextField(
      controller: login.userCtrl,
      focusNode: login.userFocus,
      enabled: !login.userLocked,
      autocorrect: false,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: 'ra_username'.tr,
        border: const OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: login.passwordCtrl,
      focusNode: login.passwordFocus,
      autocorrect: false,
      enableSuggestions: false,
      obscureText: !login.passwordVisible.value,
      onSubmitted: (_) => login.login(),
      decoration: InputDecoration(
        labelText: 'ra_emu_password'.tr,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'ra_emu_show_password'.tr,
          onPressed: login.passwordVisible.toggle,
          icon: Icon(
            login.passwordVisible.value
                ? Icons.visibility_off
                : Icons.visibility,
          ),
        ),
      ),
    ),
    const SizedBox(height: 12),
    if (login.error.value != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Snes.red),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                login.error.value!.tr,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    FilledButton.icon(
      onPressed: login.busy.value ? null : login.login,
      icon: login.busy.value
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.login_rounded),
      label: Text('ra_emu_sign_in'.tr),
    ),
  ];
}
