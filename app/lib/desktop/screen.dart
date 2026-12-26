import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../bottom/panel_scale.dart';
import '../profiles/profile_engine.dart';
import '../profiles/rudra/rudra_panel.dart';
import '../ui/app_theme.dart';
import 'game.dart';
import 'menus.dart';
import 'steer.dart';

/// One over another: the picture, the panel (which is the app's own navigator, with its dialogs), the title and the menus.
class GameScreen extends StatelessWidget {
  const GameScreen(this.game, {super.key, required this.panel});
  final Game game;
  final Widget panel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: game,
        child: panel,
        builder: (context, panel) {
          final on = game.panel;
          return ColoredBox(
            color: Colors.black,
            child: Stack(fit: StackFit.expand, children: [
              _Picture(game),
              _Panel(on: on, slide: game.slide, child: Material(type: MaterialType.transparency, child: PanelScale(bare: true, size: game.panelSize, child: panel!))),
              if (on) Positioned.fill(child: Ring(tick: game.frame)),
              if (game.atTitle) _Title(game),
              if (game.language == null && game.waiting.isNotEmpty) Center(child: Text(game.waiting, style: pixel(22, menuText))),
              MenusView(game.menus),
              TaleView(game.tale),
              if (game.note.isNotEmpty || game.song.isNotEmpty) _Note(game.note.isNotEmpty ? game.note : game.song),
            ]),
          );
        },
      );
}

class _Picture extends StatelessWidget {
  const _Picture(this.game);
  final Game game;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final ratio = 4 / 3 * (game.wide ? 344 : 256) / 256;
        final w = math.min(box.maxWidth, box.maxHeight * ratio), h = w / ratio;
        final dots = MediaQuery.devicePixelRatioOf(context);
        final id = game.texture;
        if (w <= 0 || id == null) return const SizedBox.shrink();
        game.showAt((w * dots).round(), (h * dots).round());
        return Center(
          child: SizedBox(
            width: w,
            height: h,
            child: Texture(textureId: id, filterQuality: game.filter.isEmpty ? FilterQuality.none : FilterQuality.low),
          ),
        );
      });
}

/// It comes up over the game and goes down again; nothing of it is lost meanwhile.
class _Panel extends StatefulWidget {
  const _Panel({required this.on, required this.slide, required this.child});
  final bool on, slide;
  final Widget child;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))
    ..addStatusListener((s) {
      if (s == AnimationStatus.dismissed || s == AnimationStatus.forward) setState(() {});
    });
  late final _way = Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: _move, curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(_Panel old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    if (!widget.slide) {
      _move.value = widget.on ? 1 : 0;
    } else if (widget.on) {
      _move.forward();
    } else {
      _move.reverse();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final away = _move.isDismissed && !widget.on;
    return Offstage(
      offstage: away,
      child: TickerMode(
        enabled: !away,
        child: ExcludeFocus(excluding: !widget.on, child: SlideTransition(position: _way, child: widget.child)),
      ),
    );
  }
}

/// What the navigator shows: the same panel as on Android's bottom screen.
class PanelPage extends StatelessWidget {
  const PanelPage(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final engine = Get.find<ProfileEngine>();
    return Scaffold(
      body: GameWindow(
        child: Obx(() => engine.hasGame ? RudraPanel(values: Map.of(engine.values), pad: game.steer.pad) : const SizedBox.expand()),
      ),
    );
  }
}

/// First screen: the game's own title picture, made from the player's ROM, and a row of options over it.
class _Title extends StatelessWidget {
  const _Title(this.game);
  final Game game;

  @override
  Widget build(BuildContext context) {
    final options = game.titleOptions, languages = game.languages;
    Widget button(int i, String label, {bool chosen = false}) {
      final on = game.titleAt == i;
      return GestureDetector(
        onTap: () => game.pickTitle(i),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: smallBox(selected: on),
          child: Text(label, style: heading(12, on || chosen ? Snes.gold : menuText)),
        ),
      );
    }

    return Stack(fit: StackFit.expand, children: [
      if (game.covered) Image.asset('assets/branding/cover.webp', fit: BoxFit.cover),
      Fit(
        child: Stack(children: [
          if (game.covered)
            Positioned(
              left: 24,
              top: 60,
              width: 330,
              child: Text(appName, style: heading(26, Snes.gold).copyWith(shadows: const [Shadow(offset: Offset(2, 2))])),
            ),
          Positioned(
            right: 12,
            top: 12,
            child: Row(children: [
              for (final (i, l) in languages.indexed) button(options.length + i, l.label, chosen: l == game.language),
            ]),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,  // under the title's line about Square
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (game.waiting.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: smallBox(),
                  child: Text(game.waiting, style: pixel(15, menuText)),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(fit: BoxFit.scaleDown, child: Row(children: [for (final (i, o) in options.indexed) button(i, o.$1)])),
              ),
            ]),
          ),
          Positioned(
            left: 14,
            top: 12,
            child: Text(
              game.newer == null ? 'v${game.version}' : '${'emu_update_new'.tr}: ${game.newer!.version}',
              style: pixel(14, game.newer == null ? menuText : Snes.gold).copyWith(shadows: const [Shadow(offset: Offset(1, 1))]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Fit(
          child: Align(
            alignment: const Alignment(0, 0.92),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 640),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: smallBox(),
              child: Text(text, textAlign: TextAlign.center, style: pixel(16, menuText)),
            ),
          ),
        ),
      );
}
