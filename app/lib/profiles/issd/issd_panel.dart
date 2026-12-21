import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../bottom/screen_capture_controller.dart';
import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../common/dkc_widgets.dart' show PendingAddressesNote;
import '../game_profile.dart';
import 'issd_teams.dart';

/// Bottom-screen panel for International Superstar Soccer Deluxe: flags and
/// teams, score, clock, and a radar with every player and the ball drawn
/// from RAM (no sprites passing over it, unlike the game's own radar).
class IssdPanel extends StatelessWidget {
  const IssdPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const players = 22;

  /// Radar dot colours as in the game: side 1 blue, side 2 red.
  static const homeColor = Color(0xFF2038E0);
  static const awayColor = Color(0xFFE82828);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Scoreboard(values: values),
          const SizedBox(height: 20),
          Expanded(child: _Radar(values: values)),
          const SizedBox(height: 12),
          const CropToggle(),
          PendingAddressesNote(profile: profile),
        ],
      ),
    );
  }
}

/// Whether side 1 ($0DA0, the first team picked) is on the right of the
/// game's scoreboard (bit 7 of $0DA5).
bool issdHomeOnRight(Map<String, int?> values) => (values['home_side'] ?? 0) & 0x80 != 0;

String _n(int? v) => v == null ? '?' : '$v';

class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.values});
  final Map<String, int?> values;

  String _period(int? half) => switch (half) {
        null => '',
        0 => 'issd_half_1'.tr,
        1 => 'issd_half_2'.tr,
        _ => 'issd_extra_time'.tr,
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final min = values['time_min'];
    final sec = values['time_sec'];
    final clock = min == null || sec == null
        ? '--:--'
        : '${min.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    Widget team(String flag, int? id, Color c) => Expanded(
          child: Column(children: [
            _Flag(region: flag, values: values, color: c),
            const SizedBox(height: 8),
            Text(
              issdTeamName(id) ?? '—',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ]),
        );
    // Shown as on the game's scoreboard: the coin toss can put side 1 (the
    // first team picked) on the right.
    final swapped = issdHomeOnRight(values);
    final (left, right) = swapped ? ('away', 'home') : ('home', 'away');
    Color color(String side) => side == 'home' ? IssdPanel.homeColor : IssdPanel.awayColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: Snes.panel(color: Snes.surface),
      child: Row(
        children: [
          team('flag_home', values['${left}_team'], color(left)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${_n(values['${left}_score'])} - ${_n(values['${right}_score'])}',
                style: t.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(clock,
                style: t.titleLarge?.copyWith(
                    color: Snes.yellow, fontFeatures: const [ui.FontFeature.tabularFigures()])),
            Text(_period(values['half']), style: t.labelMedium?.copyWith(color: Snes.muted)),
          ]),
          team('flag_away', values['${right}_team'], color(right)),
        ],
      ),
    );
  }
}

/// The team's flag as the game draws it on its scoreboard (copied from the
/// in-app emulator's picture); a flag icon in the side's colour until then
/// or with RetroArch.
class _Flag extends StatelessWidget {
  const _Flag({required this.region, required this.values, required this.color});
  final String region;
  final Map<String, int?> values;
  final Color color;

  static const w = 72.0, h = 48.0; // 24x16 game pixels, x3

  @override
  Widget build(BuildContext context) {
    Widget frame(Widget child) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Snes.edge),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
    final swatch = frame(ColoredBox(
        color: Snes.surfaceHigh,
        child: Icon(Icons.flag_rounded, color: color, size: 28),
      ));
    if (!Get.isRegistered<ScreenCaptureController>()) return swatch;
    final capture = Get.find<ScreenCaptureController>();
    return Obx(() {
      capture.images.length; // rebuild when a picture arrives
      final img = capture.image(region, values);
      if (img == null) return swatch;
      return frame(RawImage(image: img, fit: BoxFit.fill, filterQuality: FilterQuality.none));
    });
  }
}

/// Radar in the game's style, from RAM: world X runs 0..pitch_length and
/// Y 0..pitch_width.
class _Radar extends StatelessWidget {
  const _Radar({required this.values});
  final Map<String, int?> values;

  /// Shape of the game's radar box (about 80x50 pixels).
  static const aspect = 1.6;

  @override
  Widget build(BuildContext context) {
    final len = values['pitch_length'];
    final wid = values['pitch_width'];
    // issd-native only trusts 1024..4096 x 256..1024 (other values: not in a match).
    final ok = len != null && wid != null && len >= 1024 && len <= 4096 && wid >= 256 && wid <= 1024;
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Snes.radius),
          child: CustomPaint(
            painter: _RadarPainter(values: values, length: ok ? len : null, width: ok ? wid : null),
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({required this.values, required this.length, required this.width});

  final Map<String, int?> values;
  final int? length;
  final int? width;

  static const _bg = Color(0xFF78C0EC);
  static const _band = Color(0xFF64B0E0);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = _bg);
    // Darker middle band, as on the game's radar.
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.3, size.width, size.height * 0.4),
        Paint()..color = _band);

    final unit = size.width / 80; // one radar pixel
    final pad = unit * 2;
    final field = Rect.fromLTRB(pad, pad, size.width - pad, size.height - pad);
    final dot = Paint()..color = Colors.white;

    void dotted(Offset a, Offset b) {
      final d = b - a;
      final n = (d.distance / (unit * 2)).floor();
      for (var i = 0; i <= n; i++) {
        final p = a + d * (n == 0 ? 0 : i / n);
        canvas.drawRect(Rect.fromCenter(center: p, width: unit, height: unit), dot);
      }
    }

    void box(Rect b) {
      dotted(b.topLeft, b.topRight);
      dotted(b.bottomLeft, b.bottomRight);
      dotted(b.topLeft, b.bottomLeft);
      dotted(b.topRight, b.bottomRight);
    }

    box(field);
    dotted(field.topCenter, field.bottomCenter);
    final circleR = field.height * 0.18;
    final steps = (2 * 3.14159 * circleR / (unit * 2)).floor();
    for (var i = 0; i < steps; i++) {
      final a = i / steps * 2 * 3.14159;
      canvas.drawRect(
          Rect.fromCenter(
              center: field.center + Offset.fromDirection(a, circleR), width: unit, height: unit),
          dot);
    }
    final penW = field.width * 16.5 / 105, penH = field.height * 0.6;
    final goalW = field.width * 5.5 / 105, goalH = field.height * 0.3;
    for (final left in [true, false]) {
      final x0 = left ? field.left : field.right - penW;
      box(Rect.fromLTWH(x0, field.center.dy - penH / 2, penW, penH));
      final g0 = left ? field.left : field.right - goalW;
      box(Rect.fromLTWH(g0, field.center.dy - goalH / 2, goalW, goalH));
    }

    final len = length, wid = width;
    if (len == null || wid == null) return;
    Offset? at(int? x, int? y) {
      if (x == null || y == null || x > len || y > wid) return null;
      return Offset(field.left + x / len * field.width, field.top + y / wid * field.height);
    }

    final s = unit * 2.2;
    for (var i = 0; i < IssdPanel.players; i++) {
      if (values['player_active.$i'] == 0) continue;
      final team = values['player_team.$i'];
      if (team != null && team != 0x0D00 && team != 0x0E00) continue;
      final p = at(values['player_x.$i'], values['player_y.$i']);
      if (p == null) continue;
      final home = team == null ? i < IssdPanel.players ~/ 2 : team == 0x0D00;
      canvas.drawRect(Rect.fromCenter(center: p, width: s, height: s),
          Paint()..color = home ? IssdPanel.homeColor : IssdPanel.awayColor);
    }
    final ball = at(values['ball_x'], values['ball_y']);
    if (ball != null) {
      final b = Rect.fromCenter(center: ball, width: s * 1.2, height: s * 1.2);
      canvas.drawRect(b, Paint()..color = Colors.white);
      canvas.drawRect(
          b,
          Paint()
            ..color = Colors.black
            ..style = PaintingStyle.stroke
            ..strokeWidth = unit * 0.4);
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) => true;
}
