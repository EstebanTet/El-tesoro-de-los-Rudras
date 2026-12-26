import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../ui/app_theme.dart';
import 'pad.dart';

class Item {
  const Item(this.label, this.pick, {this.checked, this.picture, this.sample, this.note = ''});
  final String label, note;
  final VoidCallback pick;

  /// Null: something to do, not a choice.
  final bool? checked;
  final ui.Image? picture;

  /// Colours of a window, inside and letters, that the row shows.
  final (int, int)? sample;
}

class MenuPage {
  MenuPage(this.title, this.items, {String Function()? hint, this.index = 0}) : hint = hint ?? (() => '');
  final String title;
  final String Function() hint;
  final List<Item> Function() items;
  int index;
}

/// The lists over the game, one behind another: MenuListPage.kt.
class Menus extends ChangeNotifier {
  final _pages = <MenuPage>[];

  /// The last one was closed by going back.
  VoidCallback onLeave = () {};

  bool get isOpen => _pages.isNotEmpty;
  MenuPage? get page => _pages.lastOrNull;

  void open(MenuPage page) {
    _pages.add(page);
    notifyListeners();
  }

  void back() {
    if (_pages.isEmpty) return;
    _pages.removeLast();
    if (_pages.isEmpty) onLeave();
    notifyListeners();
  }

  void closeAll() {
    if (_pages.isEmpty) return;
    _pages.clear();
    notifyListeners();
  }

  /// What the rows say has changed.
  void update() => notifyListeners();

  void press(Act act) {
    final page = this.page;
    if (page == null) return;
    final items = page.items();
    switch (act) {
      case Act.b || Act.pause || Act.start:
        back();
      case Act.a when items.isNotEmpty:
        items[page.index.clamp(0, items.length - 1)].pick();
        notifyListeners();
      case Act.up || Act.left:
        _move(page, items, -1);
      case Act.down || Act.right:
        _move(page, items, 1);
      case Act.l:
        _jump(page, items, -8);
      case Act.r:
        _jump(page, items, 8);
      default:
    }
  }

  void _move(MenuPage page, List<Item> items, int by) {
    if (items.isNotEmpty) page.index = (page.index + by) % items.length;
    notifyListeners();
  }

  void _jump(MenuPage page, List<Item> items, int by) {
    if (items.isNotEmpty) page.index = (page.index + by).clamp(0, items.length - 1);
    notifyListeners();
  }
}

/// Lays out its child as in a screen of this height, whatever the real one: the Deck's or a television.
class Fit extends StatelessWidget {
  const Fit({super.key, required this.child, this.height = 480});
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.biggest.isEmpty) return const SizedBox.shrink();
        return FittedBox(child: SizedBox(width: box.maxWidth * height / box.maxHeight, height: height, child: child));
      });
}

TextStyle pixel(double size, Color color) =>
    TextStyle(fontFamily: 'PixelifySans', fontSize: size, color: color, height: 1.25, decoration: TextDecoration.none, fontWeight: FontWeight.w400);
TextStyle heading(double size, Color color) =>
    TextStyle(fontFamily: 'TitulosPixel', fontSize: size, color: color, height: 1.4, decoration: TextDecoration.none, fontWeight: FontWeight.w400);

const _selected = Color(0xFF4A3FC4), _night = Color(0xFF05052E), _indigo = Color(0xFF21137A);
const menuText = Color(0xFFF4F4FA), menuMuted = Color(0xFFB4B6D6);

/// A button or a small box in the style of the game's windows.
BoxDecoration smallBox({bool selected = false}) => BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: selected ? Snes.gold : GameWindow.frame, width: 1.5),
      gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: selected ? const [_indigo, _selected] : const [_night, _indigo]),
    );

class MenusView extends StatelessWidget {
  const MenusView(this.menus, {super.key});
  final Menus menus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: menus,
        builder: (context, _) {
          final page = menus.page;
          if (page == null) return const SizedBox.shrink();
          return ColoredBox(
            color: const Color(0xB8000018),
            child: Fit(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520, maxHeight: 452),
                  child: IntrinsicHeight(child: GameWindow(child: _List(menus, page, key: ObjectKey(page)))),
                ),
              ),
            ),
          );
        },
      );
}

class _List extends StatefulWidget {
  const _List(this.menus, this.page, {super.key});
  final Menus menus;
  final MenuPage page;

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  final _chosen = GlobalKey();
  int _seen = -1;

  void _show() {
    final at = _chosen.currentContext;
    if (at != null) Scrollable.ensureVisible(at, alignment: 0.5, duration: const Duration(milliseconds: 90));
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page, items = page.items(), hint = page.hint();
    if (items.isNotEmpty) page.index = page.index.clamp(0, items.length - 1);
    if (page.index != _seen) {
      _seen = page.index;
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(page.title, style: heading(12, menuText)),
        if (hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(hint, style: pixel(14, menuMuted))),
        const SizedBox(height: 10),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, item) in items.indexed) _row(item, i, i == page.index),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text('pc_menu_hint'.tr, textAlign: TextAlign.center, style: pixel(12, menuMuted)),
      ]),
    );
  }

  Widget _row(Item item, int i, bool on) {
    final sample = item.sample;
    final color = sample != null
        ? Color(0xFF000000 | sample.$2)
        : item.checked == true || on && item.checked == null ? Snes.gold : on ? Colors.white : menuText;
    return GestureDetector(
      key: on ? _chosen : null,
      behavior: HitTestBehavior.opaque,
      onTap: () {
        widget.page.index = i;
        widget.menus.press(Act.a);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: sample != null
            ? BoxDecoration(
                color: Color(0xFF000000 | sample.$1),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(width: 2, color: on ? Snes.gold : GameWindow.frame))
            : BoxDecoration(
                color: on ? _selected : null,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: on ? GameWindow.frame : Colors.transparent)),
        child: Row(children: [
          if (item.picture case final p?)
            Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(width: 80, height: 60, child: RawImage(image: p, fit: BoxFit.fill))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.checked == null ? item.label : '${item.checked! ? '●' : '○'}  ${item.label}', style: pixel(17, color)),
              if (item.note.isNotEmpty) Text(item.note, style: pixel(13, menuMuted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Boxes of text over the game, one after another: Tutorial.kt.
class Tale extends ChangeNotifier {
  String title = '';
  List<List<InlineSpan>> _pages = const [];
  int _at = 0, _chosen = 0;
  bool Function() _ticked = () => false;
  void Function(bool) _tick = (_) {};
  VoidCallback _closed = () {};

  bool get isOpen => _pages.isNotEmpty;

  void open(String title, List<List<InlineSpan>> pages,
      {required bool Function() ticked, required void Function(bool) tick, required VoidCallback closed}) {
    if (pages.isEmpty) return;
    this.title = title;
    _pages = pages;
    _ticked = ticked;
    _tick = tick;
    _closed = closed;
    _go(0);
  }

  bool get _last => _at == _pages.length - 1;
  List<(String, VoidCallback)> get _buttons => [
        ('emu_tutorial_close'.tr, close),
        if (!_last) ('emu_tutorial_next'.tr, () => _go(_at + 1)),
        ('${_ticked() ? '●' : '○'}  ${'emu_tutorial_never'.tr}', () {
          _tick(!_ticked());
          notifyListeners();
        }),
      ];

  void _go(int page) {
    _at = page;
    _chosen = _last ? 0 : 1;
    notifyListeners();
  }

  void close() {
    if (!isOpen) return;
    _pages = const [];
    _closed();
    notifyListeners();
  }

  void press(Act act) {
    if (!isOpen) return;
    switch (act) {
      case Act.up || Act.left:
        _chosen = (_chosen - 1) % _buttons.length;
        notifyListeners();
      case Act.down || Act.right:
        _chosen = (_chosen + 1) % _buttons.length;
        notifyListeners();
      case Act.a:
        _buttons[_chosen].$2();
      case Act.b || Act.start || Act.pause:
        close();
      default:
    }
  }
}

class TaleView extends StatelessWidget {
  const TaleView(this.tale, {super.key});
  final Tale tale;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: tale,
        builder: (context, _) {
          if (!tale.isOpen) return const SizedBox.shrink();
          Widget button(int i) {
            final (label, act) = tale._buttons[i];
            final on = i == tale._chosen;
            return GestureDetector(
              onTap: act,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: smallBox(selected: on),
                child: Text(label, textAlign: TextAlign.center, style: pixel(16, on ? Snes.gold : menuText)),
              ),
            );
          }

          final n = tale._buttons.length;
          return ColoredBox(
            color: const Color(0x70000018),
            child: Fit(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540, maxHeight: 440),
                  child: IntrinsicHeight(
                    child: GameWindow(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                          Text(tale._pages.length > 1 ? '${tale.title}  ${tale._at + 1}/${tale._pages.length}' : tale.title,
                              style: heading(12, Snes.gold)),
                          const SizedBox(height: 10),
                          Flexible(
                            child: SingleChildScrollView(
                                child: Text.rich(TextSpan(children: tale._pages[tale._at]), style: pixel(17, menuText))),
                          ),
                          const SizedBox(height: 14),
                          Row(children: [
                            for (var i = 0; i < n - 1; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: button(i))],
                          ]),
                          const SizedBox(height: 8),
                          button(n - 1),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
