import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../bottom/screen_capture_controller.dart';
import '../../bottom/top_crop_controller.dart';

import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../game_profile.dart';
import 'smk_game.dart';

/// Page shown. Kept in a controller so it survives the ~10 Hz rebuilds with
/// new RAM values.
class SmkPanelController extends GetxController {
  final page = 0.obs;

  static const pages = 2;

  void next() => page.value = (page.value + 1) % pages;
  void previous() => page.value = (page.value + pages - 1) % pages;
}

/// Bottom-screen panel for SMK, in two pages:
/// 1. Live radar of the course with every kart, and the player's race info.
/// 2. Standings: every racer by position, with their lap.
class SmkPanel extends StatelessWidget {
  const SmkPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  static const accent = Color(0xFFE53935);

  static SmkPanelController get _c => Get.isRegistered<SmkPanelController>()
      ? Get.find<SmkPanelController>()
      : Get.put(SmkPanelController(), permanent: true);

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final s = SmkState(values);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) c.next();
        if (v > 200) c.previous();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Obx(() {
          final page = c.page.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Nav(
                title: page == 0 ? 'smk_radar'.tr : 'smk_standings'.tr,
                page: page,
                onPrevious: c.previous,
                onNext: c.next,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: page == 0 ? _RadarPage(s: s) : _StandingsPage(s: s),
              ),
            ],
          );
        }),
      ),
    );
  }
}

String _n(int? v) => v == null ? '?' : '$v';

Color _colorOf(SmkRacer r) => r.character == null ? Snes.muted : Color(r.character!.color);

class _Nav extends StatelessWidget {
  const _Nav({required this.title, required this.page, required this.onPrevious, required this.onNext});

  final String title;
  final int page;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget arrow(IconData i, VoidCallback f) => IconButton.filledTonal(
      onPressed: f,
      icon: Icon(i, size: 26),
      style: IconButton.styleFrom(minimumSize: const Size(56, 38), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    );
    return Row(
      children: [
        arrow(Icons.chevron_left_rounded, onPrevious),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < SmkPanelController.pages; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == page ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == page ? SmkPanel.accent : Snes.edge,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        arrow(Icons.chevron_right_rounded, onNext),
      ],
    );
  }
}

// ---------------------------------------------------------------- page 1

/// Square radar on the left, the player's race on the right.
class _RadarPage extends StatelessWidget {
  const _RadarPage({required this.s});
  final SmkState s;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.maxHeight < c.maxWidth * 0.56 ? c.maxHeight : c.maxWidth * 0.56;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: side,
              height: side,
              padding: const EdgeInsets.all(8),
              decoration: Snes.panel(),
              child: CustomPaint(
                painter: _RadarPainter(
                  racers: s.racers,
                  line: s.courseLine,
                      road: Snes.surfaceHigh,
                  edge: Snes.edge,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _RaceInfo(s: s)),
          ],
        );
      },
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.racers,
    required this.line,
    required this.road,
    required this.edge,
  });

  final List<SmkRacer> racers;
  final List<(int, int)> line;
  final Color road;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    // Zoom on the course: the bounds of its line (whole map until known),
    // with room for the karts at the edges.
    var x0 = 0.0, y0 = 0.0, span = smkCourseSize.toDouble();
    if (line.length >= 2) {
      const pad = 48.0;
      final xs = line.map((q) => q.$1.toDouble()), ys = line.map((q) => q.$2.toDouble());
      final minX = xs.reduce(math.min) - pad, maxX = xs.reduce(math.max) + pad;
      final minY = ys.reduce(math.min) - pad, maxY = ys.reduce(math.max) + pad;
      span = math.max(maxX - minX, maxY - minY);
      x0 = (minX + maxX - span) / 2;
      y0 = (minY + maxY - span) / 2;
    }
    final k = size.width / span;
    Offset at(int x, int y) => Offset(
          ((x - x0) * k).clamp(0.0, size.width),
          ((y - y0) * k).clamp(0.0, size.height),
        );

    // Course line through the checkpoint targets.
    if (line.length >= 2) {
      final p = Path()..moveTo(at(line.first.$1, line.first.$2).dx, at(line.first.$1, line.first.$2).dy);
      for (final q in line.skip(1)) {
        final o = at(q.$1, q.$2);
        p.lineTo(o.dx, o.dy);
      }
      p.close();
      canvas.drawPath(
        p,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = (36 * k).clamp(8.0, 34.0)
          ..strokeJoin = StrokeJoin.round,
      );
      // Start: the first checkpoint.
      final start = at(line.first.$1, line.first.$2);
      canvas.drawCircle(start, (14 * k).clamp(3.0, 8.0), Paint()..color = Colors.white);
    }

    // Karts, player 1 last so it stays on top.
    final r = (30 * k).clamp(11.0, 17.0);
    for (final racer in racers.reversed) {
      if (!racer.hasPosition) continue;
      final o = at(racer.x!, racer.y!);
      final color = racer.character == null ? Colors.grey : Color(racer.character!.color);
      final me = racer.index == 0;
      final rr = me ? r * 1.45 : r;
      canvas.drawCircle(o, rr, Paint()..color = color);
      canvas.drawCircle(
        o,
        rr,
        Paint()
          ..color = me ? Colors.white : Colors.black.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = me ? 3 : 1.5,
      );
      // Character initial inside, place in a small badge.
      final initial = racer.character?.initial ?? '?';
      final tp = TextPainter(
        text: TextSpan(
          text: initial,
          style: TextStyle(
            color: Colors.black,
            fontSize: rr * (initial.length > 1 ? 0.9 : 1.15),
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
      if (racer.rank == null) continue;
      final b = Offset(o.dx + rr * 0.75, o.dy + rr * 0.75);
      final br = rr * 0.5;
      canvas.drawCircle(b, br, Paint()..color = me ? Colors.white : const Color(0xFF16151A));
      final rp = TextPainter(
        text: TextSpan(
          text: '${racer.rank}',
          style: TextStyle(color: me ? Colors.black : Colors.white, fontSize: br * 1.35, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      rp.paint(canvas, b - Offset(rp.width / 2, rp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) => true;
}

/// Position, lap, item, coins and time of player 1.
class _RaceInfo extends StatelessWidget {
  const _RaceInfo({required this.s});
  final SmkState s;

  @override
  Widget build(BuildContext context) {
    final p = s.player;
    final item = switch (s.item) {
      null => '?',
      '' => '—',
      final name => name,
    };
    const gap = SizedBox(height: 8, width: 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 6, child: _PositionTile(s: s, item: item)),
        gap,
        Expanded(
          flex: 3,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Tile(
                  label: 'smk_lap'.tr,
                  value: p.finished ? 'smk_finished'.tr : '${_n(p.lap)}/$smkLaps',
                ),
              ),
              gap,
              Expanded(
                child: _Tile(label: 'smk_coins'.tr, value: _n(s.coins), color: Snes.yellow),
              ),
            ],
          ),
        ),
        gap,
        Expanded(flex: 4, child: _Tile(label: 'smk_time'.tr, value: s.time ?? '?')),
        if (Get.isRegistered<TopCropController>()) ...[gap, const CropToggle()],
      ],
    );
  }
}

/// The player's place, large, with their character, and their item beside
/// it: the game's own item box when the in-app emulator gives it, else its
/// name.
class _PositionTile extends StatelessWidget {
  const _PositionTile({required this.s, required this.item});
  final SmkState s;
  final String item;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = s.player;
    // With no item the game's box shows the lap number: keep the picture for
    // items only.
    final box = s.item == null || s.item == '' ? null : _itemBox(s);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: Snes.panel(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: _colorOf(p), shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        p.character?.name ?? '?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: _n(p.rank),
                            style: const TextStyle(fontSize: 64, height: 1, color: SmkPanel.accent),
                          ),
                          TextSpan(
                            text: ' / ${s.racerCount}',
                            style: TextStyle(fontSize: 26, color: Snes.muted),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
          VerticalDivider(width: 20, thickness: 1, color: Snes.edge),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'smk_item'.tr.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.labelSmall?.copyWith(color: Snes.muted, letterSpacing: 1.1, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Expanded(child: Center(child: box ?? const SizedBox.shrink())),
                const SizedBox(height: 2),
                Text(
                  item,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: (box == null ? t.titleMedium : t.labelMedium)?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The game's own item box (roulette and held item), copied from the game
/// picture by the in-app emulator; null with RetroArch or before a capture.
Widget? _itemBox(SmkState s) {
  if (!Get.isRegistered<ScreenCaptureController>()) return null;
  final capture = Get.find<ScreenCaptureController>();
  return Obx(() {
    final img = capture.image('item_box', s.v);
    if (img == null) return const SizedBox.shrink();
    return AspectRatio(
      aspectRatio: img.width / img.height,
      child: RawImage(image: img, fit: BoxFit.fill, filterQuality: FilterQuality.none),
    );
  });
}

/// One race figure: small label over a value that shrinks to fit.
class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: Snes.panel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.labelSmall?.copyWith(color: Snes.muted, letterSpacing: 1.1, fontWeight: FontWeight.w700),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: color ?? Snes.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A racer's mark: their initial in a circle of their color.
class _Face extends StatelessWidget {
  const _Face({required this.racer, required this.size});
  final SmkRacer racer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = racer.character?.initial ?? '?';
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: _colorOf(racer), shape: BoxShape.circle),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.black,
          fontSize: size * (initial.length > 1 ? 0.4 : 0.5),
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- page 2

class _StandingsPage extends StatelessWidget {
  const _StandingsPage({required this.s});
  final SmkState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final rows = s.standings;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: Snes.panel(),
      child: Column(
        children: [
          for (final r in rows)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: r.index == 0
                      ? SmkPanel.accent.withValues(alpha: 0.18)
                      : Snes.surfaceHigh.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: r.index == 0 ? SmkPanel.accent : Colors.transparent, width: 1.5),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(_n(r.rank), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                    ),
                    _Face(racer: r, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        r.character?.name ?? '?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall?.copyWith(fontWeight: r.index == 0 ? FontWeight.w800 : FontWeight.w600),
                      ),
                    ),
                    if (r.index == 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          'smk_you'.tr,
                          style: t.labelMedium?.copyWith(color: SmkPanel.accent, fontWeight: FontWeight.w800),
                        ),
                      ),
                    if (r.finished)
                      const Icon(Icons.sports_score_rounded, size: 20)
                    else
                      Text('${'smk_lap'.tr} ${_n(r.lap)}/$smkLaps', style: t.labelLarge?.copyWith(color: Snes.muted)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
