import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Fits the panel to any screen: small or big, wide, square or upright. Where its area is too small
/// (or so big that everything would be tiny) it is laid out at a comfortable size, with the area's
/// own shape, and then scaled to fill it.
class PanelScale extends StatefulWidget {
  const PanelScale({super.key, required this.child, this.size = 100, this.bare = false});

  final Widget child;

  /// How big the player wants it, in per cent.
  final int size;

  /// Inside the emulator's own screen: no system bars over it.
  final bool bare;

  /// Points of the layout for each one of the area.
  static double factor(Size area, int size) {
    final w = area.width, h = area.height;
    var k = math.max(1.0, (h > w * 1.1 ? 540 : 640) / w);
    // Wide ones have their own layout, with less height.
    if (w < h * 1.7) k = math.max(k, 440 / h);
    if (w > 1100 && h > 700) k = math.max(1100 / w, 700 / h);
    // Never so big that it does not fit.
    return math.max(k * 100 / size, math.max(480 / w, math.min(k, 300 / h)));
  }

  @override
  State<PanelScale> createState() => _PanelScaleState();
}

class _PanelScaleState extends State<PanelScale> {
  Size _whole = Size.zero;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final area = mq.size;
    if (area.width <= 0 || area.height <= 0) return widget.child;
    // The keyboard may take part of the height: the size of the letters does not change for that.
    if (area.width != _whole.width || area.height > _whole.height) _whole = area;
    final k = PanelScale.factor(_whole, widget.size);
    final media = mq.copyWith(
      size: area * k,
      padding: widget.bare ? EdgeInsets.zero : mq.padding * k,
      viewPadding: widget.bare ? EdgeInsets.zero : mq.viewPadding * k,
      viewInsets: mq.viewInsets * k,
    );
    // Always the same widgets, so nothing is lost when the size changes.
    return FittedBox(
      fit: BoxFit.contain,
      alignment: Alignment.topCenter,
      child: SizedBox.fromSize(size: area * k, child: MediaQuery(data: media, child: widget.child)),
    );
  }
}
