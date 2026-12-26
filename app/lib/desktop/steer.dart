import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../profiles/rudra/rudra_pad.dart';
import '../ui/app_theme.dart';
import 'pad.dart';

/// Moves the panel with a gamepad: the directions go from one thing to the next one and, where there are none, scroll.
class Steer {
  Steer(this.navigator, {required this.keyboard, required this.close});

  final GlobalKey<NavigatorState> navigator;
  final pad = RudraPad();

  /// Opens the one of Steam: there is something to write.
  final VoidCallback keyboard;
  final VoidCallback close;

  static FocusNode? get _now => FocusManager.instance.primaryFocus;

  static bool get writing => _now?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

  void press(Act act) {
    final way = switch (act) {
      Act.up => TraversalDirection.up,
      Act.down => TraversalDirection.down,
      Act.left => TraversalDirection.left,
      Act.right => TraversalDirection.right,
      _ => null,
    };
    if (way != null) {
      final steer = pad.steer;
      return steer == null ? _go(way) : steer(_step(way) * 24);
    }
    switch (act) {
      case Act.a:
        final at = _now?.context;
        if (writing) return keyboard();
        if (at == null || _now is FocusScopeNode) {
          first();
          return;
        }
        Actions.maybeInvoke(at, const ActivateIntent());
        // What was pressed may have gone with its page.
        _soon();
      case Act.b:
        final nav = navigator.currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (writing) {
          first();
        } else if (!(pad.back?.call() ?? false)) {
          close();
        } else {
          _soon();
        }
      case Act.x:
        pad.zoom?.call(1);
      case Act.y:
        pad.zoom?.call(-1);
      case Act.l || Act.r when !(navigator.currentState?.canPop() ?? false):
        pad.turn?.call(act == Act.l ? -1 : 1);
        _soon();
      default:
    }
  }

  static Offset _step(TraversalDirection way) => switch (way) {
        TraversalDirection.up => const Offset(0, -1),
        TraversalDirection.down => const Offset(0, 1),
        TraversalDirection.left => const Offset(-1, 0),
        TraversalDirection.right => const Offset(1, 0),
      };

  /// Once the page that is coming in has taken its place.
  Future<void> _soon() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 340));
      if (_usable(_now) || first()) return;  // some pages take a moment to have anything
    }
  }

  Rect _screen() {
    final box = navigator.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size) : Rect.zero;
  }

  /// Now and then, with the panel on sight: in a battle its choices change by themselves.
  void keep() {
    if (!_usable(_now)) first();
  }

  /// A page beside the one on sight may keep what was chosen in it.
  bool _usable(FocusNode? n) {
    if (n == null || n is FocusScopeNode || !(n.context?.mounted ?? false) || !n.canRequestFocus) return false;
    final screen = _screen(), x = n.rect.center.dx;
    return x >= screen.left && x <= screen.right;
  }

  void _go(TraversalDirection way) {
    final now = _now;
    if (!_usable(now)) {
      if (!first()) _scroll(way);
      return;
    }
    if (now!.focusInDirection(way)) return;
    _scroll(way, then: now);
  }

  /// The things of the page on sight, without its tabs.
  List<FocusNode> _things() {
    final now = _now;
    final scope = now is FocusScopeNode ? now : now?.nearestScope;
    if (scope == null) return const [];
    final place = _screen();
    return [
      for (final n in scope.traversalDescendants)
        if (_usable(n) && place.overlaps(n.rect) && n.context!.findAncestorWidgetOfExactType<TabBar>() == null) n,
    ];
  }

  bool first() {
    final things = _things();
    if (things.isEmpty) return false;
    // At the left of the highest row.
    final top = things.map((n) => n.rect.top).reduce(math.min);
    final row = things.where((n) => n.rect.top < top + 24);
    row.reduce((a, b) => a.rect.left <= b.rect.left ? a : b).requestFocus();
    return true;
  }

  /// The list on sight, whatever has been chosen.
  ScrollableState? _list([FocusNode? from]) {
    final context = from?.context ?? navigator.currentContext;
    if (context == null) return null;
    ScrollableState? found = from == null ? null : Scrollable.maybeOf(context, axis: Axis.vertical);
    if (found != null) return found;
    final screen = _screen();
    void look(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        final box = s.context.findRenderObject();
        if (s.position.axis == Axis.vertical && box is RenderBox && box.hasSize && s.position.hasContentDimensions && s.position.maxScrollExtent > 0) {
          final at = box.localToGlobal(Offset.zero);
          if (at.dx > screen.left - 10 && at.dx < screen.right && box.size.height > 60) found = s;
        }
      }
      e.visitChildren(look);
    }

    navigator.currentContext!.visitChildElements(look);
    return found;
  }

  void _scroll(TraversalDirection way, {FocusNode? then}) {
    final by = _step(way).dy;
    final list = by == 0 ? null : _list(then);
    if (list == null) return;
    final p = list.position;
    final to = (p.pixels + by * p.viewportDimension * 0.4).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (to == p.pixels) return;
    p.animateTo(to, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
  }

  /// With the other stick, a step of each frame.
  void look(Offset way) {
    if (pad.steer case final steer?) return steer(way * 7);
    final list = way.dy == 0 ? null : _list(_usable(_now) ? _now : null);
    if (list == null) return;
    final p = list.position;
    p.jumpTo((p.pixels + way.dy * 11).clamp(p.minScrollExtent, p.maxScrollExtent));
  }
}

/// Around what has been chosen, wherever it is.
class Ring extends StatefulWidget {
  const Ring({super.key, this.tick});
  final VoidCallback? tick;

  @override
  State<Ring> createState() => _RingState();
}

class _RingState extends State<Ring> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) {
    widget.tick?.call();
    final now = _find();
    if (now != _at) setState(() => _at = now);
  })
    ..start();
  Rect? _at;

  Rect? _find() {
    final n = FocusManager.instance.primaryFocus;
    final box = context.findRenderObject();
    if (Steer.writing) return null;  // a box to write in has its own frame
    if (n == null || n is FocusScopeNode || n.context == null || !n.context!.mounted || box is! RenderBox || !box.hasSize) return null;
    final r = n.rect;
    return r.isEmpty || !r.isFinite ? null : MatrixUtils.transformRect(Matrix4.inverted(box.getTransformTo(null)), r);
  }

  @override
  void initState() {
    super.initState();
    _ticker;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Stack(children: [
          if (_at case final at?)
            Positioned.fromRect(
              rect: at.inflate(3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Snes.gold, width: 3),
                ),
              ),
            ),
        ]),
      );
}
