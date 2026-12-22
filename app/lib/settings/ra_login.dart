import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/retroachievements/ra_models.dart';
import '../ui/app_theme.dart';
import 'settings_controller.dart';

const _raSite = 'https://retroachievements.org';

Future<void> _open(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/* The three actions of the card share one row: less padding than the default buttons, which
   leave room for two at most on a narrow card. */
final _compactButton = ButtonStyle(
  visualDensity: VisualDensity.compact,
  padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 10)),
);

/// Connected account: avatar, user, points, profile link, sign out.
class RaAccountCard extends GetView<SettingsController> {
  const RaAccountCard({super.key, required this.profile});
  final RaProfile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pic = profile.userPic;
    return Obx(() {
      final pending = controller.emulatorLogin.loginPending;
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: Snes.panel(color: Snes.surface, border: pending ? Snes.yellow : Snes.green),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 72,
                child: pic == null
                    ? ColoredBox(
                        color: Snes.surfaceHigh,
                        child: Icon(Icons.person_rounded, size: 40, color: Snes.muted))
                    : Image.network(
                        pic.startsWith('http') ? pic : 'https://media.retroachievements.org$pic',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                            color: Snes.surfaceHigh,
                            child: Icon(Icons.person_rounded, size: 40, color: Snes.muted)),
                      ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(profile.user,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    if (pending) const _PendingTag(),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 16, runSpacing: 4, children: [
                    _Points(
                        icon: Icons.emoji_events_rounded,
                        color: Snes.yellow,
                        text: 'ra_points_hardcore'.trParams({'points': '${profile.totalPoints}'})),
                    _Points(
                        icon: Icons.emoji_events_outlined,
                        color: Snes.muted,
                        text: 'ra_points_softcore'.trParams({'points': '${profile.softcorePoints}'})),
                  ]),
                  const SizedBox(height: 8),
                  Obx(() {
                    final error = controller.raEmulatorError.value;
                    if (error == null) return const SizedBox(height: 4);
                    return Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text(error.tr,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Snes.red)),
                    );
                  }),
                  const SizedBox(height: 8),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    FilledButton.tonalIcon(
                      style: _compactButton,
                      onPressed: () => _open('$_raSite/user/${Uri.encodeComponent(profile.user)}'),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text('ra_view_profile'.tr),
                    ),
                    if (controller.emulatorLogin.status.value.loggedIn)
                      TextButton.icon(
                        style: _compactButton,
                        onPressed: controller.emulatorLogin.logout,
                        icon: const Icon(Icons.lock_open_rounded, size: 18),
                        label: Text('ra_emu_log_out'.tr),
                      ),
                    TextButton.icon(
                      style: _compactButton,
                      onPressed: controller.clearRetroAchievements,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text('ra_remove'.tr),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _Points extends StatelessWidget {
  const _Points({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ]);
}

class RaCheckingCard extends StatelessWidget {
  const RaCheckingCard({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: Snes.panel(color: Snes.surface),
        child: Row(children: [
          const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Text('ra_checking'.tr),
        ]),
      );
}

/// Sign-in with user name and Web API key, as numbered steps.
class RaLoginForm extends GetView<SettingsController> {
  const RaLoginForm({super.key});

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && text.isNotEmpty) controller.raKeyCtrl.text = text;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: Snes.panel(color: Snes.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Step(
            n: 1,
            title: 'ra_step_key'.tr,
            child: OutlinedButton.icon(
              onPressed: () => _open('$_raSite/settings'),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text('ra_open_site'.tr),
            ),
          ),
          _Step(
            n: 2,
            title: 'ra_step_fill'.tr,
            // On a narrow screen the fields drop their leading icons and use
            // the full width, or their labels get cut off.
            child: LayoutBuilder(builder: (context, box) {
              final narrow = box.maxWidth < narrowSettingsWidth;
              const compact = VisualDensity.compact;
              return Column(children: [
                TextField(
                  controller: controller.raUserCtrl,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: '* ${'ra_username'.tr}',
                    prefixIcon:
                        narrow ? null : const Icon(Icons.person_rounded),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Obx(() => TextField(
                      controller: controller.raKeyCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: !controller.raKeyVisible.value,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: '* ${'ra_api_key'.tr}',
                        helperText: 'ra_api_key_help'.tr,
                        helperMaxLines: 3,
                        prefixIcon:
                            narrow ? null : const Icon(Icons.key_rounded),
                        border: const OutlineInputBorder(),
                        suffixIcon:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'ra_paste'.tr,
                            visualDensity: narrow ? compact : null,
                            onPressed: _paste,
                            icon: const Icon(Icons.content_paste_rounded),
                          ),
                          IconButton(
                            tooltip: 'ra_show_key'.tr,
                            visualDensity: narrow ? compact : null,
                            onPressed: () => controller.raKeyVisible.toggle(),
                            icon: Icon(controller.raKeyVisible.value
                                ? Icons.visibility_off
                                : Icons.visibility),
                          ),
                        ]),
                      ),
                    )),
                const SizedBox(height: 12),
                Obx(() => TextField(
                      controller: controller.raPasswordCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: !controller.raPasswordVisible.value,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => controller.saveRetroAchievements(),
                      decoration: InputDecoration(
                        labelText: 'ra_password_optional'.tr,
                        helperText: 'ra_password_help'.tr,
                        helperMaxLines: 3,
                        prefixIcon: narrow
                            ? null
                            : const Icon(Icons.lock_outline_rounded),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'ra_emu_show_password'.tr,
                          visualDensity: narrow ? compact : null,
                          onPressed: () => controller.raPasswordVisible.toggle(),
                          icon: Icon(controller.raPasswordVisible.value
                              ? Icons.visibility_off
                              : Icons.visibility),
                        ),
                      ),
                    )),
              ]);
            }),
          ),
          Obx(() {
            final e = controller.raError.value;
            if (e == null) return const SizedBox.shrink();
            return Container(
              margin: const EdgeInsets.only(bottom: 14, left: 44),
              padding: const EdgeInsets.all(12),
              decoration: Snes.panel(color: Snes.red.withValues(alpha: 0.12), border: Snes.red),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: Snes.red),
                const SizedBox(width: 10),
                Expanded(child: Text(e.tr, style: t.bodyMedium)),
              ]),
            );
          }),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: FilledButton.icon(
              onPressed: controller.saveRetroAchievements,
              icon: const Icon(Icons.login_rounded),
              label: Text('ra_connect'.tr),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.child});
  final int n;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final dot = Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: Snes.purple, shape: BoxShape.circle),
          child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
        );
        final head = Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 10),
          child: Text(title, style: Theme.of(context).textTheme.bodyMedium),
        );
        // Narrow screen: the step's content takes the full width under the
        // number and title instead of keeping the number's indent.
        if (box.maxWidth < narrowSettingsWidth) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                dot,
                const SizedBox(width: 14),
                Expanded(child: head),
              ]),
              child,
            ]),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            dot,
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                head,
                child,
              ]),
            ),
          ]),
        );
      });
}

class _PendingTag extends StatelessWidget {
  const _PendingTag();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: Snes.yellow, borderRadius: BorderRadius.circular(6)),
        child: Text('ra_login_pending_tag'.tr,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Snes.bg)),
      );
}
