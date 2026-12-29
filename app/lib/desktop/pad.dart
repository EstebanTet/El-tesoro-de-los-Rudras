import 'dart:async';

/// What a button does.
enum Act {
  up, down, left, right, a, b, x, y, l, r, start, select,
  panel('pc_do_panel'), pause('pc_do_pause'), fast('pc_do_fast'), rewind('pc_do_rewind'), saves('pc_do_saves'), speed('pc_do_speed');

  const Act([this.label = '']);

  /// Of those that are the port's own; those of the console have their name.
  final String label;

  bool get isPort => label.isNotEmpty;

  /// In the console's pad (libretro).
  int get bit => switch (this) {
        b => 1 << 0, y => 1 << 1, select => 1 << 2, start => 1 << 3, up => 1 << 4, down => 1 << 5,
        left => 1 << 6, right => 1 << 7, a => 1 << 8, x => 1 << 9, l => 1 << 10, r => 1 << 11,
        _ => 0,
      };
}

/// The physical buttons, as rudras_pad_start tells them, by position: the names are those of a Steam Deck,
/// but for Select and Start: it calls them View and Menu, and they only have a drawing.
abstract final class PadKey {
  static const a = 1 << 0, b = 1 << 1, x = 1 << 2, y = 1 << 3, view = 1 << 4, menu = 1 << 6, l3 = 1 << 7, r3 = 1 << 8,
      l1 = 1 << 9, r1 = 1 << 10, up = 1 << 11, down = 1 << 12, left = 1 << 13, right = 1 << 14, l2 = 1 << 21, r2 = 1 << 22;
  static const stickUp = 1 << 23, stickDown = 1 << 24, stickLeft = 1 << 25, stickRight = 1 << 26;
  static const lookUp = 1 << 27, lookDown = 1 << 28, lookLeft = 1 << 29, lookRight = 1 << 30;
  static const directions = up | down | left | right | stickUp | stickDown | stickLeft | stickRight | lookUp | lookDown | lookLeft | lookRight;

  static const _names = {
    a: 'A', b: 'B', x: 'X', y: 'Y', view: 'Select', 1 << 5: 'Steam', menu: 'Start', l3: 'L3', r3: 'R3', l1: 'L1', r1: 'R1',
    1 << 15: 'Misc', 1 << 16: 'R4', 1 << 17: 'L4', 1 << 18: 'R5', 1 << 19: 'L5', 1 << 20: 'Touchpad', l2: 'L2', r2: 'R2',
  };

  /// Those with no name written on them, and the text that says which they are.
  static const _where = {view: 'pc_where_select', menu: 'pc_where_start', l3: 'pc_where_l3', r3: 'pc_where_r3'};
  static List<String> where(int mask) => [for (final e in _where.entries) if (mask & e.key != 0) e.value];

  static String name(int mask) => [for (final e in _names.entries) if (mask & e.key != 0) e.value].join(' + ');
}

/// Which buttons do what. One thing may need several at once.
class PadMap {
  PadMap(this.keys);

  static const usual = {
    Act.a: PadKey.a, Act.b: PadKey.b, Act.x: PadKey.x, Act.y: PadKey.y, Act.l: PadKey.l1, Act.r: PadKey.r1, Act.start: PadKey.menu, Act.select: PadKey.view,
    Act.panel: PadKey.r3, Act.pause: PadKey.l2, Act.fast: PadKey.r2, Act.rewind: PadKey.l3,
  };

  factory PadMap.from(Map<String, dynamic> saved) => PadMap({
        for (final act in Act.values)
          if (saved.containsKey(act.name)) act: saved[act.name] as int else act: ?usual[act],
      });

  final Map<Act, int> keys;

  Map<String, int> toJson() => {for (final act in Act.values) if (act.index > Act.right.index) act.name: keys[act] ?? 0};

  /// As in a Super Nintendo (A on the right), instead of by the letters written on the buttons.
  bool get byPlace => keys[Act.a] == PadKey.b && keys[Act.b] == PadKey.a;
  void setByPlace(bool on) => keys.addAll(on
      ? {Act.a: PadKey.b, Act.b: PadKey.a, Act.x: PadKey.y, Act.y: PadKey.x}
      : {Act.a: PadKey.a, Act.b: PadKey.b, Act.x: PadKey.x, Act.y: PadKey.y});

  /// What had those buttons takes the ones that [act] leaves.
  void assign(Act act, int mask) {
    final before = keys[act] ?? 0;
    for (final other in Act.values) {
      if (other != act && mask != 0 && keys[other] == mask) keys[other] = before;
    }
    keys[act] = mask;
  }
}

/// Turns the buttons held into what they do.
class Pad {
  Pad(this.map);
  PadMap map;

  /// Buttons that have been part of a combination: they do nothing else until released.
  int _spent = 0;

  Set<Act> held(int bits) {
    _spent &= bits;
    final out = <Act>{};
    for (final (act, a, b) in const [
      (Act.up, PadKey.up, PadKey.stickUp), (Act.down, PadKey.down, PadKey.stickDown),
      (Act.left, PadKey.left, PadKey.stickLeft), (Act.right, PadKey.right, PadKey.stickRight),
    ]) {
      if (bits & (a | b) != 0) out.add(act);
    }
    bool several(int mask) => mask & (mask - 1) != 0;
    for (final MapEntry(key: act, value: mask) in map.keys.entries) {
      if (several(mask) && bits & mask == mask) {
        out.add(act);
        _spent |= mask;
      }
    }
    for (final MapEntry(key: act, value: mask) in map.keys.entries) {
      if (mask != 0 && !several(mask) && bits & mask & ~_spent != 0) out.add(act);
    }
    return out;
  }
}

/// Says again a direction that stays held, as a keyboard does.
class Again {
  Again(this._say);
  final void Function(Act) _say;
  Timer? _timer;
  Act? _act;

  void now(Set<Act> held) {
    final act = [Act.up, Act.down, Act.left, Act.right].where(held.contains).firstOrNull;
    if (act == _act) return;
    stop();
    if (act == null) return;
    _act = act;
    _timer = Timer(const Duration(milliseconds: 380), () {
      _timer = Timer.periodic(const Duration(milliseconds: 95), (_) => _say(act));
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _act = null;
  }
}
