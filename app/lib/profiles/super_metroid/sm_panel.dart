import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../bottom/tile_icon_controller.dart';
import '../../ui/app_theme.dart';
import '../common/crop_toggle.dart';
import '../game_profile.dart';
import 'sm_game.dart';

/// Which page of the Super Metroid panel is shown. Kept in a controller so
/// the page survives the ~10 Hz rebuilds with new RAM values.
class SmPanelController extends GetxController {
  final page = 0.obs;

  /// Values of the last frame outside a door transition. During a door the
  /// room position changes before Samus' position does, so the map would
  /// jump (and re-zoom) for a moment; it shows this frame instead.
  Map<String, int?>? stableMap;

  /// Game states 9..Bh: door transition (PJBoy's RAM map, $0998).
  static bool inDoor(int? state) => state != null && state >= 0x9 && state <= 0xB;

  Map<String, int?> mapValues(Map<String, int?> values) {
    if (inDoor(values['game_state']) && stableMap != null) return stableMap!;
    return stableMap = values;
  }

  static const pages = 3;

  /// The full-screen map is open (tap on the small map; X closes it).
  final mapOpen = false.obs;

  /// Pan and zoom of the full-screen map, kept across the ~10 Hz rebuilds.
  final mapTransform = TransformationController();

  /// Whether the full-screen map was centred on Samus since it opened.
  bool mapCentred = false;

  void openMap() {
    mapCentred = false;
    mapOpen.value = true;
  }

  void closeMap() => mapOpen.value = false;

  @override
  void onClose() {
    mapTransform.dispose();
    super.onClose();
  }

  void next() => page.value = (page.value + 1) % pages;
  void previous() => page.value = (page.value + pages - 1) % pages;
}

/// Bottom-screen panel for Super Metroid, in two pages without scrolling:
/// 1. HUD (area, time, energy, ammo) and the explored map.
/// 2. Items and beams, with the item %.
/// 3. Bosses and mini-bosses.
/// Arrows or a horizontal swipe switch pages.
class SmPanel extends StatelessWidget {
  const SmPanel({super.key, required this.profile, required this.values});

  final GameProfile profile;
  final Map<String, int?> values;

  /// Samus' suit orange and the HUD's energy green.
  static const orange = Color(0xFFF08A24);
  static const energy = Color(0xFF5BD46A);

  static SmPanelController get _c => Get.isRegistered<SmPanelController>()
      ? Get.find<SmPanelController>()
      : Get.put(SmPanelController(), permanent: true);

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final s = SmState(values);
    return Obx(() => c.mapOpen.value
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: _FullMap(s: s, map: SmMap(c.mapValues(values)), c: c),
          )
        : _pages(c, s));
  }

  Widget _pages(SmPanelController c, SmState s) {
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
                title: ['sm_map', 'sm_items', 'sm_bosses'][page].tr,
                page: page,
                onPrevious: c.previous,
                onNext: c.next,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: switch (page) {
                  0 => _MapPage(s: s, map: SmMap(c.mapValues(values))),
                  1 => _ItemsPage(s: s),
                  _ => _BossesPage(s: s),
                },
              ),
            ],
          );
        }),
      ),
    );
  }
}

String _n(int? v) => v == null ? '?' : '$v';

class _Nav extends StatelessWidget {
  const _Nav({
    required this.title,
    required this.page,
    required this.onPrevious,
    required this.onNext,
  });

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
          style: IconButton.styleFrom(
            minimumSize: const Size(56, 38),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        );
    return Row(children: [
      arrow(Icons.chevron_left_rounded, onPrevious),
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < SmPanelController.pages; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == page ? SmPanel.orange : Snes.edge,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ]),
      ),
      arrow(Icons.chevron_right_rounded, onNext),
    ]);
  }
}

// ---------------------------------------------------------------- page 1

class _MapPage extends StatelessWidget {
  const _MapPage({required this.s, required this.map});
  final SmState s;
  final SmMap map;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hud(s: s),
        const SizedBox(height: 8),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: SmPanel._c.openMap,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: Snes.panel(),
              child: Stack(children: [
                Positioned.fill(child: _MapView(map: map)),
                // Hint that the map opens in full.
                Positioned(
                  right: 0,
                  top: 0,
                  child: Icon(Icons.open_in_full_rounded, size: 20, color: Snes.muted),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Area, energy (digits + tanks, as on the game's HUD), reserve and time in
/// one row; ammo, tools and the view switch in another. Kept low, so the map
/// gets the rest of the page.
class _Hud extends StatelessWidget {
  const _Hud({required this.s});
  final SmState s;

  /// The game shows up to 14 tanks in two rows of 7.
  static const _tank = 11.0, _tankGap = 3.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tanks = s.tanks ?? 0;
    final full = s.fullTanks ?? 0;
    final reserveMax = s.v['reserve_max'];
    final selected = s.hudItem;
    // One item: the game's icon (a fallback with RetroArch, which has no
    // icons) and its count, dimmed until found; framed in its colour while
    // selected, as the game highlights it.
    Widget slot({
      required int index,
      required bool found,
      required Color color,
      required String icon,
      required Widget fallback,
      String? count,
    }) {
      final on = selected == index;
      return Opacity(
        opacity: found ? 1 : 0.35,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? color : Colors.transparent, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _GameIcon(id: icon, on: on, fallback: fallback),
            if (count != null) ...[
              const SizedBox(width: 5),
              Text(count, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      );
    }

    Widget ammo(String label, String key, Color color, int index) {
      final max = s.v['${key}_max'];
      return slot(
        index: index,
        found: max != 0,
        color: color,
        icon: key,
        fallback: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, maxLines: 1, style: t.labelMedium?.copyWith(color: Snes.muted)),
        ]),
        count: '${_n(s.v[key])}/${_n(max)}',
      );
    }

    Widget tool(String name, IconData icon, int index, String gameIcon) => slot(
          index: index,
          found: s.has(smItems.firstWhere((i) => i.name == name)) == true,
          color: Snes.lavender,
          icon: gameIcon,
          fallback: Icon(icon, size: 20, color: selected == index ? Snes.lavender : Snes.muted),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      decoration: Snes.panel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            // Short fixed names; the right end is what shrinks to fit.
            Text(s.area ?? '?',
                maxLines: 1,
                style: t.titleLarge?.copyWith(color: SmPanel.orange, fontWeight: FontWeight.w800)),
            const SizedBox(width: 14),
            Text(
              s.energyDigits == null ? '?' : s.energyDigits!.toString().padLeft(2, '0'),
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: SmPanel.energy),
            ),
            if (tanks > 0) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: tanks.clamp(1, 7) * (_tank + _tankGap) - _tankGap,
                child: Wrap(spacing: _tankGap, runSpacing: _tankGap, children: [
                  for (var i = 0; i < tanks; i++)
                    Container(
                      width: _tank,
                      height: _tank,
                      decoration: BoxDecoration(
                        color: i < full ? SmPanel.energy : Colors.transparent,
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: SmPanel.energy, width: 1.5),
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(width: 10),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(children: [
                  if (reserveMax != null && reserveMax > 0) ...[
                    Text('${'sm_reserve'.tr} ${_n(s.v['reserve'])}/$reserveMax',
                        style: t.labelMedium?.copyWith(color: Snes.muted)),
                    const SizedBox(width: 12),
                  ],
                  Icon(Icons.timer_outlined, size: 18, color: Snes.muted),
                  const SizedBox(width: 4),
                  Text(s.time ?? '?', style: t.titleSmall),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  ammo('Missiles', 'missiles', Snes.red, 1),
                  ammo('Super', 'supers', Snes.green, 2),
                  ammo('P. Bombs', 'power_bombs', Snes.yellow, 3),
                  tool('Grapple Beam', Icons.link_rounded, 4, 'grapple'),
                  tool('X-Ray Scope', Icons.visibility_rounded, 5, 'xray'),
                ]),
              ),
            ),
            if (s.v['game_state'] != null) const CropToggle(compact: true),
          ]),
        ],
      ),
    );
  }
}

/// One of the game's own HUD icons, drawn from its video RAM by the in-app
/// emulator (highlighted when [on], as the game shows the selected item);
/// [fallback] with RetroArch or before the game has loaded the icons.
class _GameIcon extends StatelessWidget {
  const _GameIcon({required this.id, required this.on, required this.fallback});
  final String id;
  final bool on;
  final Widget fallback;

  /// Logical pixels per SNES pixel.
  static const scale = 2.0;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<TileIconController>()) return fallback;
    final icons = Get.find<TileIconController>();
    return Obx(() {
      final img = icons.image(id, on: on);
      if (img == null) return fallback;
      return RawImage(
        image: img,
        width: img.width * scale,
        height: img.height * scale,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
    });
  }
}

/// Explored tiles of the current area, drawn by DSnes from the explored bits
/// (no game graphics), zoomed to what has been explored, with Samus' tile.
class _MapView extends StatelessWidget {
  const _MapView({required this.map});
  final SmMap map;

  static const room = Color(0xFFC8407E);

  @override
  Widget build(BuildContext context) {
    if (!map.known) {
      return Center(
        child: Text('?', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Snes.muted)),
      );
    }
    var x0 = SmMap.width, y0 = SmMap.height, x1 = -1, y1 = -1;
    void grow(int x, int y) {
      if (x < x0) x0 = x;
      if (y < y0) y0 = y;
      if (x > x1) x1 = x;
      if (y > y1) y1 = y;
    }

    for (var y = 0; y < SmMap.height; y++) {
      for (var x = 0; x < SmMap.width; x++) {
        if (map.explored(x, y) == true) grow(x, y);
      }
    }
    final samus = map.samus;
    if (samus != null) grow(samus.$1, samus.$2);
    if (x1 < 0) {
      x0 = 0;
      y0 = 0;
      x1 = 0;
      y1 = 0;
    }
    return LayoutBuilder(builder: (context, c) {
      // One tile around the explored part, at least 10 x 6 tiles, then
      // widened or heightened to the box's shape so the tiles stay square.
      const pad = 1;
      var ax0 = x0 - pad, ay0 = y0 - pad, ax1 = x1 + pad, ay1 = y1 + pad;
      while (ax1 - ax0 + 1 < 10) {
        ax0--;
        ax1++;
      }
      while (ay1 - ay0 + 1 < 6) {
        ay0--;
        ay1++;
      }
      if (c.maxHeight > 0 && c.maxWidth > 0) {
        final aspect = c.maxWidth / c.maxHeight;
        while ((ax1 - ax0 + 1) / (ay1 - ay0 + 1) < aspect - 0.1) {
          ax0--;
          ax1++;
        }
        while ((ax1 - ax0 + 1) / (ay1 - ay0 + 1) > aspect + 0.1) {
          ay0--;
          ay1++;
        }
      }
      final cols = ax1 - ax0 + 1, rows = ay1 - ay0 + 1;
      final tile = [c.maxWidth / cols, c.maxHeight / rows, 44.0].reduce((a, b) => a < b ? a : b);
      return Center(
        child: SizedBox(
          width: tile * cols,
          height: tile * rows,
          child: CustomPaint(
            painter: _MapPainter(
              map: map,
              x0: ax0,
              y0: ay0,
              cols: cols,
              rows: rows,
              samus: samus,
              grid: Snes.edge,
              room: room,
              marker: SmPanel.orange,
            ),
          ),
        ),
      );
    });
  }
}

/// The whole area map on the bottom screen, to pan and zoom with the
/// fingers; opens centred on Samus. The X button closes it.
class _FullMap extends StatelessWidget {
  const _FullMap({required this.s, required this.map, required this.c});
  final SmState s;
  final SmMap map;
  final SmPanelController c;

  /// Logical pixels per map tile at zoom 1.
  static const tile = 32.0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: Snes.panel(),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(
          child: LayoutBuilder(builder: (context, box) {
            if (!c.mapCentred && box.maxWidth > 0) {
              c.mapCentred = true;
              final at = map.samus ?? (SmMap.width ~/ 2, SmMap.height ~/ 2);
              final dx = box.maxWidth / 2 - (at.$1 + 0.5) * tile;
              final dy = box.maxHeight / 2 - (at.$2 + 0.5) * tile;
              c.mapTransform.value = Matrix4.translationValues(dx, dy, 0);
            }
            return InteractiveViewer(
              transformationController: c.mapTransform,
              constrained: false,
              boundaryMargin: EdgeInsets.symmetric(
                horizontal: box.maxWidth / 2,
                vertical: box.maxHeight / 2,
              ),
              minScale: 0.3,
              maxScale: 4,
              child: SizedBox(
                width: SmMap.width * tile,
                height: SmMap.height * tile,
                child: map.known
                    ? CustomPaint(
                        painter: _MapPainter(
                          map: map,
                          x0: 0,
                          y0: 0,
                          cols: SmMap.width,
                          rows: SmMap.height,
                          samus: map.samus,
                          grid: Snes.edge,
                          room: _MapView.room,
                          marker: SmPanel.orange,
                        ),
                      )
                    : null,
              ),
            );
          }),
        ),
        Positioned(
          left: 16,
          top: 12,
          right: 80,
          child: Text(s.area ?? '?',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.titleLarge?.copyWith(color: SmPanel.orange, fontWeight: FontWeight.w800)),
        ),
        Positioned(
          right: 8,
          top: 8,
          child: IconButton.filledTonal(
            onPressed: c.closeMap,
            tooltip: 'sm_map_close'.tr,
            icon: const Icon(Icons.close_rounded, size: 28),
            style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
          ),
        ),
      ]),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.map,
    required this.x0,
    required this.y0,
    required this.cols,
    required this.rows,
    required this.samus,
    required this.grid,
    required this.room,
    required this.marker,
  });

  final SmMap map;
  final int x0, y0, cols, rows;
  final (int, int)? samus;
  final Color grid, room, marker;

  @override
  void paint(Canvas canvas, Size size) {
    final tile = size.width / cols;
    final dot = Paint()..color = grid.withValues(alpha: 0.6);
    final fill = Paint()..color = room;
    final edge = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (tile / 8).clamp(1.0, 2.5);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = x0 + c, y = y0 + r;
        final rect = Rect.fromLTWH(c * tile, r * tile, tile, tile);
        if (map.explored(x, y) == true) {
          canvas.drawRect(rect.deflate(0.5), fill);
          // Outline only where the explored area ends.
          final p = Path();
          if (map.explored(x, y - 1) != true) p..moveTo(rect.left, rect.top)..lineTo(rect.right, rect.top);
          if (map.explored(x, y + 1) != true) p..moveTo(rect.left, rect.bottom)..lineTo(rect.right, rect.bottom);
          if (map.explored(x - 1, y) != true) p..moveTo(rect.left, rect.top)..lineTo(rect.left, rect.bottom);
          if (map.explored(x + 1, y) != true) p..moveTo(rect.right, rect.top)..lineTo(rect.right, rect.bottom);
          canvas.drawPath(p, edge);
        } else {
          canvas.drawCircle(rect.center, (tile / 14).clamp(0.6, 1.8), dot);
        }
      }
    }
    final s = samus;
    if (s != null) {
      final c = s.$1 - x0, r = s.$2 - y0;
      if (c >= 0 && c < cols && r >= 0 && r < rows) {
        final center = Rect.fromLTWH(c * tile, r * tile, tile, tile).center;
        canvas.drawCircle(center, tile * 0.34, Paint()..color = marker);
        canvas.drawCircle(
          center,
          tile * 0.34,
          Paint()
            ..color = Colors.black
            ..style = PaintingStyle.stroke
            ..strokeWidth = (tile / 10).clamp(1.0, 2.0),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

// ---------------------------------------------------------------- page 2

/// Icon of each item and beam (DSnes' own, not game graphics).
const _itemIcons = <String, IconData>{
  'Morph Ball': Icons.radio_button_checked_rounded,
  'Bombs': Icons.flare_rounded,
  'Spring Ball': Icons.sports_baseball_rounded,
  'Hi-Jump Boots': Icons.keyboard_double_arrow_up_rounded,
  'Speed Booster': Icons.speed_rounded,
  'Space Jump': Icons.rocket_launch_rounded,
  'Screw Attack': Icons.cyclone_rounded,
  'Varia Suit': Icons.shield_rounded,
  'Gravity Suit': Icons.shield_moon_rounded,
  'Grapple Beam': Icons.link_rounded,
  'X-Ray Scope': Icons.visibility_rounded,
  'Charge Beam': Icons.bolt_rounded,
  'Ice Beam': Icons.ac_unit_rounded,
  'Wave Beam': Icons.waves_rounded,
  'Spazer': Icons.reorder_rounded,
  'Plasma Beam': Icons.whatshot_rounded,
};

const _bossColors = <String, Color>{
  'Kraid': Color(0xFF4FB477),
  'Phantoon': Color(0xFF9C6ADE),
  'Draygon': Color(0xFF3FB6C6),
  'Ridley': Color(0xFFE5484D),
};

/// Fits [child] laid out at [width] x at least [minHeight] into the space
/// given, scaling down only when the window is smaller than that.
class _Fit extends StatelessWidget {
  const _Fit({required this.builder});
  final Widget Function(double width, double height) builder;

  static const minW = 440.0, minH = 300.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth < minW ? minW : c.maxWidth;
      final h = c.maxHeight < minH ? minH : c.maxHeight;
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(width: w, height: h, child: builder(w, h)),
      );
    });
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(),
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(color: Snes.muted, letterSpacing: 1.4, fontWeight: FontWeight.w700));
  }
}

/// Items and beams in a 6-column grid sized to fill the page: two rows of
/// equipment, one of beams, the item % on top.
class _ItemsPage extends StatelessWidget {
  const _ItemsPage({required this.s});
  final SmState s;

  static const beamColor = Color(0xFF5AA9F0);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final count = s.itemCount;
    return _Fit(builder: (w, h) {
      const cols = 6, gap = 6.0, header = 34.0, label = 22.0;
      final tileW = (w - gap * (cols - 1)) / cols;
      // 3 rows of tiles; what is left after the header and two labels.
      final tileH = ((h - header - 2 * label - 2 * gap - 8) / 3).clamp(48.0, tileW * 1.1);
      Widget row(List<SmItem> items, Color color) => Wrap(spacing: gap, runSpacing: gap, children: [
            for (final i in items)
              SizedBox(
                width: tileW,
                height: tileH,
                child: _ItemTile(item: i, color: color, have: s.has(i), on: s.has(i, equipped: true)),
              ),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: header,
          child: Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: (count ?? 0) / 100,
                  minHeight: 10,
                  color: SmPanel.orange,
                  backgroundColor: Snes.edge,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(count == null ? '?%' : '$count%',
                style: t.headlineSmall?.copyWith(color: SmPanel.orange, fontWeight: FontWeight.w800)),
          ]),
        ),
        SizedBox(height: label, child: Align(alignment: Alignment.bottomLeft, child: _SectionTitle('sm_equipment'.tr))),
        const SizedBox(height: 4),
        row(smItems, SmPanel.orange),
        SizedBox(height: label, child: Align(alignment: Alignment.bottomLeft, child: _SectionTitle('sm_beams'.tr))),
        const SizedBox(height: 4),
        row(smBeams, beamColor),
      ]);
    });
  }
}

/// One item: lit when found and switched on, outlined with "OFF" when found
/// but switched off in the pause menu, dark when not found yet.
class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.color, required this.have, required this.on});

  final SmItem item;
  final Color color;
  final bool? have;
  final bool? on;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final found = have == true;
    final off = found && on == false;
    final fg = found ? (off ? color.withValues(alpha: 0.7) : color) : Snes.muted.withValues(alpha: 0.45);
    return LayoutBuilder(builder: (context, c) {
      final icon = (c.maxHeight * 0.4).clamp(18.0, 40.0);
      return Container(
        padding: const EdgeInsets.fromLTRB(3, 6, 3, 5),
        decoration: BoxDecoration(
          color: found && !off ? color.withValues(alpha: 0.16) : Snes.surfaceHigh.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: found ? color.withValues(alpha: off ? 0.45 : 0.9) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Stack(children: [
          Positioned.fill(
            child: Column(children: [
              Expanded(child: Center(child: Icon(_itemIcons[item.name] ?? Icons.help_outline, size: icon, color: fg))),
              Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: t.labelSmall?.copyWith(
                  fontSize: 11,
                  height: 1.1,
                  color: found ? Snes.text : Snes.muted.withValues(alpha: 0.7),
                  fontWeight: found ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ]),
          ),
          if (have == null)
            Positioned(top: 0, right: 2, child: Text('?', style: t.labelSmall?.copyWith(color: Snes.muted))),
          if (off)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(color: Snes.edge, borderRadius: BorderRadius.circular(4)),
                child: Text('OFF', style: t.labelSmall?.copyWith(fontSize: 9, color: Snes.text)),
              ),
            ),
        ]),
      );
    });
  }
}

/// The four main bosses as large cards, the count, and the mini-bosses.
class _BossesPage extends StatelessWidget {
  const _BossesPage({required this.s});
  final SmState s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final majors = smBosses.where((b) => b.major).toList();
    final minors = smBosses.where((b) => !b.major).toList();
    final defeated = majors.where((b) => s.defeated(b) == true).length;
    return _Fit(builder: (w, h) {
      const gap = 8.0, chipH = 38.0;
      final chipW = (w - 2 * gap) / 3;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final b in majors) ...[
              if (b != majors.first) const SizedBox(width: gap),
              Expanded(child: _BossTile(boss: b, defeated: s.defeated(b))),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _SectionTitle('sm_minibosses'.tr)),
          Text('${'sm_bosses'.tr}: $defeated / ${majors.length}',
              style: t.titleSmall?.copyWith(color: SmPanel.orange, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: gap, runSpacing: gap, children: [
          for (final b in minors)
            SizedBox(width: chipW, height: chipH, child: _MiniBoss(boss: b, defeated: s.defeated(b))),
        ]),
      ]);
    });
  }
}

/// A main boss: a coloured emblem with its initial, filled once beaten.
class _BossTile extends StatelessWidget {
  const _BossTile({required this.boss, required this.defeated});
  final SmBoss boss;
  final bool? defeated;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = _bossColors[boss.name] ?? SmPanel.orange;
    final done = defeated == true;
    return LayoutBuilder(builder: (context, c) {
      final e = (c.maxHeight * 0.5).clamp(36.0, c.maxWidth * 0.7);
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: done ? color.withValues(alpha: 0.16) : Snes.surfaceHigh.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: done ? color : Snes.edge, width: 2),
        ),
        child: Column(children: [
          Expanded(
            child: Center(
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: e,
                  height: e,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? color : Colors.transparent,
                    border: Border.all(color: color.withValues(alpha: done ? 1 : 0.6), width: 3),
                  ),
                  child: Text(
                    boss.name[0],
                    style: t.headlineMedium?.copyWith(
                      fontSize: e * 0.48,
                      fontWeight: FontWeight.w900,
                      color: done ? Colors.black : color.withValues(alpha: 0.85),
                    ),
                  ),
                ),
                if (done)
                  Positioned(
                    right: -4,
                    bottom: -2,
                    child: Container(
                      decoration: BoxDecoration(color: Snes.surface, shape: BoxShape.circle),
                      child: Icon(Icons.check_circle_rounded, size: e * 0.38, color: Snes.green),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            defeated == null ? '${boss.name} ?' : boss.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall?.copyWith(
              color: done ? Snes.text : Snes.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
        ]),
      );
    });
  }
}

class _MiniBoss extends StatelessWidget {
  const _MiniBoss({required this.boss, required this.defeated});
  final SmBoss boss;
  final bool? defeated;

  @override
  Widget build(BuildContext context) {
    final done = defeated == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: done ? Snes.green.withValues(alpha: 0.16) : Snes.surfaceHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: done ? Snes.green : Snes.edge, width: 1.5),
      ),
      child: Row(children: [
        Icon(
          defeated == null
              ? Icons.help_outline_rounded
              : (done ? Icons.check_circle_rounded : Icons.circle_outlined),
          size: 18,
          color: done ? Snes.green : Snes.muted,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(boss.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: done ? Snes.text : Snes.muted,
                    fontWeight: FontWeight.w700,
                  )),
        ),
      ]),
    );
  }
}
