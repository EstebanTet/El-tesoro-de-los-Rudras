import 'package:flutter/services.dart';

/// Buttons of the SNES pad that the app uses (in-app navigation now, the
/// in-app emulator later). Labels are the pad's own, not translated.
enum SnesButton {
  up('↑'),
  down('↓'),
  left('←'),
  right('→'),
  a('A'),
  b('B'),
  x('X'),
  y('Y'),
  l('L'),
  r('R'),
  select('SELECT'),
  start('START');

  const SnesButton(this.label);
  final String label;
}

/// Physical key (Flutter logical key id) for each [SnesButton]. Pure logic.
class ControlsMapping {
  const ControlsMapping(this.keys);

  final Map<SnesButton, int> keys;

  /// Each letter is itself, as on a pad with Nintendo's layout: the AYN Thor and most handhelds.
  static final defaults = ControlsMapping({
    ...byPosition.keys,
    SnesButton.a: LogicalKeyboardKey.gameButtonA.keyId,
    SnesButton.b: LogicalKeyboardKey.gameButtonB.keyId,
    SnesButton.x: LogicalKeyboardKey.gameButtonX.keyId,
    SnesButton.y: LogicalKeyboardKey.gameButtonY.keyId,
  });

  /// For a pad with Xbox's layout, by the place of each button: the bottom one (BUTTON_A) is SNES B, the
  /// right one (BUTTON_B) is SNES A, left (BUTTON_X) is Y, top (BUTTON_Y) is X. It was the default before 1.5.1.
  static final byPosition = ControlsMapping({
    SnesButton.up: LogicalKeyboardKey.arrowUp.keyId,
    SnesButton.down: LogicalKeyboardKey.arrowDown.keyId,
    SnesButton.left: LogicalKeyboardKey.arrowLeft.keyId,
    SnesButton.right: LogicalKeyboardKey.arrowRight.keyId,
    SnesButton.b: LogicalKeyboardKey.gameButtonA.keyId,
    SnesButton.a: LogicalKeyboardKey.gameButtonB.keyId,
    SnesButton.y: LogicalKeyboardKey.gameButtonX.keyId,
    SnesButton.x: LogicalKeyboardKey.gameButtonY.keyId,
    SnesButton.l: LogicalKeyboardKey.gameButtonLeft1.keyId,
    SnesButton.r: LogicalKeyboardKey.gameButtonRight1.keyId,
    SnesButton.select: LogicalKeyboardKey.gameButtonSelect.keyId,
    SnesButton.start: LogicalKeyboardKey.gameButtonStart.keyId,
  });

  /// SNES button a physical key is assigned to, if any.
  SnesButton? buttonFor(int keyId) {
    for (final e in keys.entries) {
      if (e.value == keyId) return e.key;
    }
    return null;
  }

  /// Assigns [keyId] to [button]. A key drives one button only, so the
  /// button that had it gets [button]'s old key (swap).
  ControlsMapping assign(SnesButton button, int keyId) {
    final next = Map.of(keys);
    final previousOwner = buttonFor(keyId);
    final oldKey = next[button];
    next[button] = keyId;
    if (previousOwner != null && previousOwner != button) {
      if (oldKey == null) {
        next.remove(previousOwner);
      } else {
        next[previousOwner] = oldKey;
      }
    }
    return ControlsMapping(next);
  }

  /// Keys the in-app emulator keeps for itself (L2: pause menu, R2: hold to
  /// fast-forward x2). They cannot be assigned to a SNES button.
  static final reserved = {
    LogicalKeyboardKey.gameButtonLeft2.keyId,
    LogicalKeyboardKey.gameButtonRight2.keyId,
  };

  static bool isReserved(int keyId) => reserved.contains(keyId);

  /// libretro RETRO_DEVICE_ID_JOYPAD_* bit of each button, as the in-app
  /// emulator expects it.
  static const libretroBits = <SnesButton, int>{
    SnesButton.b: 0,
    SnesButton.y: 1,
    SnesButton.select: 2,
    SnesButton.start: 3,
    SnesButton.up: 4,
    SnesButton.down: 5,
    SnesButton.left: 6,
    SnesButton.right: 7,
    SnesButton.a: 8,
    SnesButton.x: 9,
    SnesButton.l: 10,
    SnesButton.r: 11,
  };

  /// Android key code -> libretro bit, for the in-app emulator. Every Android
  /// key code that Flutter reports as the assigned key is included.
  Map<int, int> androidKeyBits() {
    final out = <int, int>{};
    for (final e in kAndroidToLogicalKey.entries) {
      if (isReserved(e.value.keyId)) continue;
      final button = buttonFor(e.value.keyId);
      if (button != null) out[e.key] = libretroBits[button]!;
    }
    return out;
  }

  bool get isDefault => same(defaults);

  bool same(ControlsMapping other) =>
      keys.length == other.keys.length && other.keys.entries.every((e) => keys[e.key] == e.value);

  Map<String, int> toJson() => {for (final e in keys.entries) e.key.name: e.value};

  /// Unknown names are ignored; missing buttons fall back to the default.
  factory ControlsMapping.fromJson(Map<dynamic, dynamic>? j) {
    final keys = Map.of(defaults.keys);
    if (j != null) {
      for (final b in SnesButton.values) {
        final v = j[b.name];
        if (v is num && !isReserved(v.toInt())) keys[b] = v.toInt();
      }
    }
    return ControlsMapping(keys);
  }

  /// Short name of a physical key for the screen ("A", "L1", "↑"...).
  static String keyName(int keyId) {
    final short = _short[keyId];
    if (short != null) return short;
    final k = LogicalKeyboardKey.findKeyByKeyId(keyId);
    final label = k?.keyLabel ?? '';
    return label.isNotEmpty ? label : '#${keyId.toRadixString(16)}';
  }

  static final _short = <int, String>{
    LogicalKeyboardKey.arrowUp.keyId: '↑',
    LogicalKeyboardKey.arrowDown.keyId: '↓',
    LogicalKeyboardKey.arrowLeft.keyId: '←',
    LogicalKeyboardKey.arrowRight.keyId: '→',
    LogicalKeyboardKey.gameButtonA.keyId: 'A',
    LogicalKeyboardKey.gameButtonB.keyId: 'B',
    LogicalKeyboardKey.gameButtonC.keyId: 'C',
    LogicalKeyboardKey.gameButtonX.keyId: 'X',
    LogicalKeyboardKey.gameButtonY.keyId: 'Y',
    LogicalKeyboardKey.gameButtonZ.keyId: 'Z',
    LogicalKeyboardKey.gameButtonLeft1.keyId: 'L1',
    LogicalKeyboardKey.gameButtonRight1.keyId: 'R1',
    LogicalKeyboardKey.gameButtonLeft2.keyId: 'L2',
    LogicalKeyboardKey.gameButtonRight2.keyId: 'R2',
    LogicalKeyboardKey.gameButtonThumbLeft.keyId: 'L3',
    LogicalKeyboardKey.gameButtonThumbRight.keyId: 'R3',
    LogicalKeyboardKey.gameButtonStart.keyId: 'Start',
    LogicalKeyboardKey.gameButtonSelect.keyId: 'Select',
    LogicalKeyboardKey.gameButtonMode.keyId: 'Mode',
    LogicalKeyboardKey.select.keyId: 'OK',
  };
}
