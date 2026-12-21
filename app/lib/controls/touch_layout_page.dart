import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/settings_service.dart';
import '../ui/app_theme.dart';

/// Upright phone layout of the built-in emulator, in logical pixels of a
/// [w] x [h] screen with a camera cutout of [cutout] at the top. Same rules
/// as `PortraitLayout.kt` (native side), which reads the saved fractions.
class TouchLayoutGeometry {
  TouchLayoutGeometry(this.w, this.h, this.cutout);
  final double w;
  final double h;
  final double cutout;

  /// The on-screen pad's height.
  double get padHeight => math.min((h - cutout) / 2, w * 3 / 5);

  /// The picture's height (4:3, full width when it fits).
  double get gameHeight => math.min(w * 3 / 4, h - cutout);

  /// Default pad top: above a margin of 7% of the height.
  double get defaultPadTop => h - h * 0.07 - padHeight;

  /// Default picture top: centered between the cutout and the pad.
  double get defaultGameTop => cutout + math.max(0.0, (defaultPadTop - cutout - gameHeight) / 2);

  double clampGame(double top) => top.clamp(cutout, math.max(cutout, h - gameHeight));
  double clampPad(double top) => top.clamp(0.0, math.max(0.0, h - padHeight));

  double gameTop(double? fraction) =>
      fraction == null ? defaultGameTop : clampGame(fraction * h);
  double padTop(double? fraction) => fraction == null ? defaultPadTop : clampPad(fraction * h);
}

/// Settings → Controls → Adjust position: drag the picture and the
/// on-screen pad, then save or restore the default layout.
class TouchLayoutController extends GetxController {
  TouchLayoutController({AppConfig Function()? read, Future<void> Function(AppConfig)? write})
      : _read = read ?? (() => Get.find<SettingsService>().config.value),
        _write = write ?? ((c) => Get.find<SettingsService>().update(c));

  final AppConfig Function() _read;
  final Future<void> Function(AppConfig) _write;

  /// Tops as fractions of the screen height; null = default.
  final gameTop = RxnDouble();
  final padTop = RxnDouble();

  /// What a drag moves: 'game' or 'pad' (null: nothing).
  String? dragging;

  bool get diagonals => _read().touchDiagonals;

  @override
  void onInit() {
    super.onInit();
    gameTop.value = _read().portraitGameTop;
    padTop.value = _read().portraitPadTop;
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void onClose() {
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.onClose();
  }

  void startDrag(Offset p, TouchLayoutGeometry g) {
    final pt = g.padTop(padTop.value);
    final gt = g.gameTop(gameTop.value);
    // The pad is drawn over the picture, so it wins where they overlap.
    if (p.dy >= pt && p.dy <= pt + g.padHeight) {
      dragging = 'pad';
    } else if (p.dy >= gt && p.dy <= gt + g.gameHeight) {
      dragging = 'game';
    } else {
      dragging = null;
    }
  }

  void drag(double dy, TouchLayoutGeometry g) {
    switch (dragging) {
      case 'pad':
        padTop.value = g.clampPad(g.padTop(padTop.value) + dy) / g.h;
      case 'game':
        gameTop.value = g.clampGame(g.gameTop(gameTop.value) + dy) / g.h;
    }
  }

  void endDrag() => dragging = null;

  /// Shows the default layout; [save] keeps it.
  void restore() {
    gameTop.value = null;
    padTop.value = null;
  }

  Future<void> save() async {
    final c = _read().withDefaultPortraitLayout();
    await _write(c.copyWith(portraitGameTop: gameTop.value, portraitPadTop: padTop.value));
    Get.back();
  }
}

class TouchLayoutBinding extends Bindings {
  @override
  void dependencies() => Get.lazyPut(() => TouchLayoutController());
}

class TouchLayoutPage extends GetView<TouchLayoutController> {
  const TouchLayoutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final cutout = math.max(mq.viewPadding.top, mq.padding.top);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(builder: (context, box) {
        final g = TouchLayoutGeometry(box.maxWidth, box.maxHeight, cutout);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (d) => controller.startDrag(d.localPosition, g),
          onVerticalDragUpdate: (d) => controller.drag(d.delta.dy, g),
          onVerticalDragEnd: (_) => controller.endDrag(),
          child: Obx(() {
            final gt = g.gameTop(controller.gameTop.value);
            final pt = g.padTop(controller.padTop.value);
            return Stack(children: [
              Positioned(
                left: (g.w - g.gameHeight * 4 / 3).clamp(0.0, g.w) / 2,
                top: gt,
                width: math.min(g.w, g.gameHeight * 4 / 3),
                height: g.gameHeight,
                child: const _FakeGame(),
              ),
              Positioned(
                left: 0,
                top: pt,
                width: g.w,
                height: g.padHeight,
                child: CustomPaint(
                  key: const ValueKey('touch-layout-pad'),
                  painter: TouchPadPainter(
                    diagonals: controller.diagonals,
                    overlay: pt < gt + g.gameHeight && pt + g.padHeight > gt,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                top: cutout + 8,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(Snes.radius),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('touch_layout_hint'.tr,
                        style: t.bodyMedium?.copyWith(color: Colors.white)),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          onPressed: controller.restore,
                          child: Text('touch_layout_restore'.tr),
                        ),
                        TextButton(onPressed: Get.back, child: Text('cancel'.tr)),
                        FilledButton(
                          onPressed: controller.save,
                          child: Text('save'.tr),
                        ),
                      ],
                    ),
                  ]),
                ),
              ),
            ]);
          }),
        );
      }),
    );
  }
}

/// A stand-in for the game: the app's logo on a dusk gradient.
class _FakeGame extends StatelessWidget {
  const _FakeGame();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B2D7A), Color(0xFF6C5FD3), Color(0xFFE88A4A)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: Image.asset('assets/branding/logo.png', height: box.maxHeight * 0.5),
        ),
      ),
    );
  }
}

/// The on-screen pad as `TouchControls.kt` draws it upright (same
/// geometry), for the layout editor.
class TouchPadPainter extends CustomPainter {
  TouchPadPainter({required this.diagonals, this.overlay = false});
  final bool diagonals;

  /// Over the picture: lighter, as the emulator draws it there.
  final bool overlay;

  Color get _idle => overlay ? const Color(0x1AFFFFFF) : const Color(0x33FFFFFF);
  Color get _stroke => overlay ? const Color(0x66FFFFFF) : const Color(0x8CFFFFFF);
  Color get _text => overlay ? const Color(0x99FFFFFF) : const Color(0xCCFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final u = math.min(w / 9.5, size.height / 5.6);
    final top = (size.height - 5.6 * u) / 2;
    final fill = Paint()..color = _idle;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.04
      ..color = _stroke;

    void label(String s, Offset c, double fontSize) {
      final tp = TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(color: _text, fontSize: fontSize, fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    void pill(Rect r, String s, double fontSize) {
      final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, stroke);
      label(s, r.center, fontSize);
    }

    void round(Offset c, double r, String s) {
      canvas.drawCircle(c, r, fill);
      canvas.drawCircle(c, r, stroke);
      label(s, c, u * 0.42);
    }

    pill(Rect.fromLTRB(0.4 * u, top + 0.35 * u, 2.9 * u, top + 1.1 * u), 'L', u * 0.42);
    pill(Rect.fromLTRB(w - 2.9 * u, top + 0.35 * u, w - 0.4 * u, top + 1.1 * u), 'R', u * 0.42);
    round(Offset(w / 2 - 0.8 * u, top + 0.72 * u), 0.38 * u, '❚❚');
    round(Offset(w / 2 + 0.8 * u, top + 0.72 * u), 0.38 * u, '»');

    final cy = top + 2.95 * u;
    final dx = math.max(w * 0.24, 1.7 * u);
    final arm = 1.45 * u;
    final half = 0.42 * u;
    final plus = Path()
      ..moveTo(dx - half, cy - arm)
      ..lineTo(dx + half, cy - arm)
      ..lineTo(dx + half, cy - half)
      ..lineTo(dx + arm, cy - half)
      ..lineTo(dx + arm, cy + half)
      ..lineTo(dx + half, cy + half)
      ..lineTo(dx + half, cy + arm)
      ..lineTo(dx - half, cy + arm)
      ..lineTo(dx - half, cy + half)
      ..lineTo(dx - arm, cy + half)
      ..lineTo(dx - arm, cy - half)
      ..lineTo(dx - half, cy - half)
      ..close();
    canvas.drawPath(plus, fill);
    canvas.drawPath(plus, stroke);
    if (diagonals) {
      const k = 0.7071;
      final tip = 1.55 * u * k;
      final base = 1.15 * u * k;
      final wing = 0.28 * u * k;
      for (final (sx, sy) in const [(1, 1), (-1, 1), (-1, -1), (1, -1)]) {
        final tri = Path()
          ..moveTo(dx + sx * tip, cy + sy * tip)
          ..lineTo(dx + sx * (base - wing), cy + sy * (base + wing))
          ..lineTo(dx + sx * (base + wing), cy + sy * (base - wing))
          ..close();
        canvas.drawPath(tri, fill);
        canvas.drawPath(tri, stroke);
      }
    }

    final fx = math.min(w * 0.76, w - 1.7 * u);
    final off = 0.95 * u;
    final br = 0.5 * u;
    round(Offset(fx, cy - off), br, 'X');
    round(Offset(fx + off, cy), br, 'A');
    round(Offset(fx, cy + off), br, 'B');
    round(Offset(fx - off, cy), br, 'Y');

    final sy = top + 5.1 * u;
    pill(Rect.fromLTRB(w / 2 - 2.0 * u, sy - 0.25 * u, w / 2 - 0.4 * u, sy + 0.25 * u), 'SELECT',
        u * 0.26);
    pill(Rect.fromLTRB(w / 2 + 0.4 * u, sy - 0.25 * u, w / 2 + 2.0 * u, sy + 0.25 * u), 'START',
        u * 0.26);
  }

  @override
  bool shouldRepaint(TouchPadPainter old) => old.diagonals != diagonals || old.overlay != overlay;
}
