import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'controls_mapping.dart';
import 'controls_service.dart';
import '../core/display_bridge.dart';
import '../ui/app_theme.dart';

/// Settings → Controls: press the handheld's buttons to see them light up
/// on the pad; tap a pad button, then press a physical button to assign it.
class ControlsController extends GetxController {
  final controls = Get.find<ControlsService>();

  /// A phone with one screen: no built-in pad, so only a USB or Bluetooth
  /// controller can show up. An empty display list (tests) is not a phone.
  bool get onPhone {
    if (!Get.isRegistered<DisplayBridge>()) return false;
    final d = Get.find<DisplayBridge>().displays;
    return d.isNotEmpty && d.every((x) => x.isDefault);
  }

  @override
  void onInit() {
    super.onInit();
    controls.pressed.clear();
    controls.testing.value = true;
    controls.refreshGamepads();
  }

  Future<void> confirmReset() async {
    final ok = await Get.dialog<bool>(AlertDialog(
      title: Text('controls_reset'.tr),
      content: Text('controls_reset_confirm'.tr),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: Text('cancel'.tr)),
        FilledButton(onPressed: () => Get.back(result: true), child: Text('controls_reset'.tr)),
      ],
    ));
    if (ok == true) controls.resetToDefaults();
  }

  @override
  void onClose() {
    controls.cancelCapture();
    controls.testing.value = false;
    controls.pressed.clear();
    super.onClose();
  }
}

class ControlsBinding extends Bindings {
  @override
  void dependencies() => Get.lazyPut(ControlsController.new);
}

class ControlsPage extends GetView<ControlsController> {
  const ControlsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = controller.controls;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: AppTitle('controls'.tr),
      ),
      // Wide screens: info on the left, the pad scaled to the room left on
      // the right, all on one screen. Narrow screens: one scrolling column.
      body: LayoutBuilder(builder: (context, box) {
        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Obx(() => _Gamepads(pads: c.gamepads.toList(), onPhone: controller.onPhone)),
            const SizedBox(height: 12),
            Obx(() {
              final b = c.capturing.value;
              c.gamepads.length; // rebuild when controllers come and go
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(14),
                decoration: Snes.panel(
                  color: b == null ? Snes.surface : Snes.yellow.withValues(alpha: 0.14),
                  border: b == null ? Snes.edge : Snes.yellow,
                ),
                child: Row(children: [
                  Icon(b == null ? Icons.touch_app_rounded : Icons.keyboard_rounded,
                      color: b == null ? Snes.lavender : Snes.yellow),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      b != null
                          ? 'controls_press_for'.trParams({'button': b.label})
                          : (c.canAssign ? 'controls_help'.tr : 'controls_help_no_gamepad'.tr),
                      style: t.bodyMedium,
                    ),
                  ),
                ]),
              );
            }),
            const SizedBox(height: 12),
            Obx(() {
              final k = c.lastKey.value;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: Snes.panel(color: Snes.surface),
                child: Row(children: [
                  Expanded(
                    child: Text('controls_last_key_label'.tr,
                        style: t.bodyMedium?.copyWith(color: Snes.muted)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    k == null ? '—' : ControlsMapping.keyName(k),
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ]),
              );
            }),
            const SizedBox(height: 12),
            Text('controls_layout'.tr, style: t.bodyMedium?.copyWith(color: Snes.muted)),
            const SizedBox(height: 6),
            Obx(() => Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (name, layout) in [
                    ('controls_layout_nintendo', ControlsMapping.defaults),
                    ('controls_layout_xbox', ControlsMapping.byPosition),
                  ])
                    ChoiceChip(
                      label: Text(name.tr),
                      labelStyle: TextStyle(color: c.mapping.value.same(layout) ? Snes.yellow : null),
                      checkmarkColor: Snes.yellow,
                      selected: c.mapping.value.same(layout),
                      onSelected: (_) => c.useLayout(layout),
                    ),
                ])),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Obx(() => FilledButton.tonalIcon(
                    onPressed: c.mapping.value.isDefault ? null : controller.confirmReset,
                    icon: const Icon(Icons.restore),
                    label: Text('controls_reset'.tr),
                  )),
            ),
            const SizedBox(height: 14),
            Text('controls_scope'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
            const SizedBox(height: 4),
            Text('controls_reserved'.tr, style: t.bodySmall?.copyWith(color: Snes.muted)),
          ],
        );
        if (box.maxWidth < 700) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [info, const SizedBox(height: 16), const FittedBox(child: _Pad())],
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: (box.maxWidth * 0.4).clamp(280.0, 440.0),
                child: SingleChildScrollView(child: info),
              ),
              const SizedBox(width: 20),
              const Expanded(child: Center(child: FittedBox(child: _Pad()))),
            ],
          ),
        );
      }),
    );
  }
}

class _Gamepads extends StatelessWidget {
  const _Gamepads({required this.pads, required this.onPhone});
  final List<Gamepad> pads;
  final bool onPhone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(IconData icon, Color color, String title, String sub) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(sub, style: t.bodySmall?.copyWith(color: Snes.muted)),
              ]),
            ),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: Snes.panel(color: Snes.surface),
      child: pads.isEmpty
          ? row(Icons.gamepad_outlined, Snes.muted, 'controls_no_gamepad'.tr,
              (onPhone ? 'controls_no_gamepad_phone' : 'controls_no_gamepad_help').tr)
          : Column(children: [
              for (final p in pads)
                row(
                  p.keyboard ? Icons.keyboard_rounded : Icons.sports_esports_rounded,
                  Snes.green,
                  p.name,
                  p.keyboard
                      ? 'controls_keyboard'.tr
                      : p.external == false
                          ? 'controls_builtin'.tr
                          : (p.external == true ? 'controls_external'.tr : 'controls_connected'.tr),
                ),
            ]),
    );
  }
}

/// SNES-style pad, drawn at a fixed 640×300 and scaled to fit.
class _Pad extends StatelessWidget {
  const _Pad();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 640,
      height: 300,
      child: Stack(children: [
        Positioned.fill(
          top: 30,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Snes.shell,
              borderRadius: BorderRadius.circular(130),
              border: Border.all(color: const Color(0xFFB2AFBE), width: 3),
            ),
          ),
        ),
        // Dark wells under the D-pad and the face buttons.
        Positioned(
          left: 34, top: 76, width: 192, height: 192,
          child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xFFC4C1CD), shape: BoxShape.circle),
          ),
        ),
        Positioned(
          left: 414, top: 66, width: 212, height: 212,
          child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xFF8E86C4), borderRadius: BorderRadius.circular(106)),
          ),
        ),
        const Positioned(left: 40, top: 0, child: _Btn(SnesButton.l, w: 150, h: 44)),
        const Positioned(right: 40, top: 0, child: _Btn(SnesButton.r, w: 150, h: 44)),
        // D-pad
        const Positioned(left: 105, top: 90, child: _Btn(SnesButton.up, w: 50, h: 56)),
        const Positioned(left: 105, top: 196, child: _Btn(SnesButton.down, w: 50, h: 56)),
        const Positioned(left: 49, top: 146, child: _Btn(SnesButton.left, w: 56, h: 50)),
        const Positioned(left: 155, top: 146, child: _Btn(SnesButton.right, w: 56, h: 50)),
        const Positioned(left: 255, top: 160, child: _Btn(SnesButton.select, w: 60, h: 30)),
        const Positioned(left: 325, top: 160, child: _Btn(SnesButton.start, w: 60, h: 30)),
        // Face buttons (SNES colours)
        const Positioned(left: 490, top: 80, child: _Btn(SnesButton.x, round: true)),
        const Positioned(left: 430, top: 140, child: _Btn(SnesButton.y, round: true)),
        const Positioned(left: 550, top: 140, child: _Btn(SnesButton.a, round: true)),
        const Positioned(left: 490, top: 200, child: _Btn(SnesButton.b, round: true)),
      ]),
    );
  }
}

class _Btn extends GetView<ControlsController> {
  const _Btn(this.button, {this.w = 64, this.h = 64, this.round = false});

  final SnesButton button;
  final double w;
  final double h;
  final bool round;

  static const _colors = {
    SnesButton.a: Snes.red,
    SnesButton.b: Snes.yellow,
    SnesButton.x: Snes.blue,
    SnesButton.y: Snes.green,
  };

  @override
  Widget build(BuildContext context) {
    final c = controller.controls;
    return Obx(() {
      final down = c.isPressed(button);
      final waiting = c.capturing.value == button;
      final key = c.mapping.value.keys[button];
      final enabled = c.canAssign;
      final base = _colors[button] ?? const Color(0xFF3A3742);
      return Semantics(
        button: true,
        enabled: enabled,
        label: 'controls_button_semantics'.trParams({
          'button': button.label,
          'key': key == null ? '—' : ControlsMapping.keyName(key),
        }),
        child: GestureDetector(
          onTap: enabled ? () => c.capture(button) : null,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: enabled ? 1 : 0.55,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: w,
              height: h,
              decoration: BoxDecoration(
                color: down ? Colors.white : base.withValues(alpha: waiting ? 1 : 0.85),
                shape: round ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: round ? null : BorderRadius.circular(10),
                border: Border.all(
                  color: waiting ? Snes.lavender : Colors.black38,
                  width: waiting ? 4 : 2,
                ),
                boxShadow: down
                    ? const [BoxShadow(color: Colors.white70, blurRadius: 16)]
                    : null,
              ),
              child: FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(button.label,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: down ? Colors.black : Colors.white)),
                    Text(
                      waiting ? '…' : (key == null ? '—' : ControlsMapping.keyName(key)),
                      style: TextStyle(fontSize: 10, color: down ? Colors.black54 : Colors.white70),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
