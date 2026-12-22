import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'controls_mapping.dart';

/// A connected game controller or physical keyboard, as Android reports it.
class Gamepad {
  const Gamepad({required this.id, required this.name, this.external, this.keyboard = false});
  final int id;
  final String name;

  /// null when Android is older than 10 (cannot tell).
  final bool? external;

  /// A USB or Bluetooth keyboard, or a pad in keyboard mode.
  final bool keyboard;
}

/// Gamepad state for the top engine: the SNES button mapping (persisted),
/// keys held right now, the button waiting for a new key, and the
/// connected controllers.
///
/// The mapping drives the app itself (see `ControlsShortcuts`) and the game
/// (sent as Android key codes when it starts).
class ControlsService extends GetxService {
  ControlsService({
    Map<dynamic, dynamic>? Function()? read,
    void Function(Map<String, int>)? write,
    MethodChannel? channel,
  })  : _read = read ?? (() => GetStorage().read<Map>(_storageKey)),
        _write = write ?? ((m) => GetStorage().write(_storageKey, m)),
        _channel = channel ?? const MethodChannel('com.sebappz.dsnes/input');

  static const _storageKey = 'controls';
  static const _layoutKey = 'layout';  // saved since there are two to choose from

  final Map<dynamic, dynamic>? Function() _read;
  final void Function(Map<String, int>) _write;
  final MethodChannel _channel;

  final mapping = ControlsMapping.defaults.obs;

  /// Logical key ids held down now.
  final pressed = <int>{}.obs;

  /// Last key seen (for the tester, also keys no button uses).
  final lastKey = RxnInt();

  /// Button waiting for a physical key ([capture]).
  final capturing = Rxn<SnesButton>();

  /// While the controls screen is open every key is only shown, never
  /// acted on (B must not close the screen while testing).
  final testing = false.obs;

  final gamepads = <Gamepad>[].obs;

  @override
  void onInit() {
    super.onInit();
    final saved = _read();
    final m = ControlsMapping.fromJson(saved);
    // Before 1.5.1 the default was by position: whoever only had that gets the new one.
    mapping.value = saved?[_layoutKey] == null && m.same(ControlsMapping.byPosition) ? ControlsMapping.defaults : m;
    HardwareKeyboard.instance.addHandler(_onKey);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'gamepadsChanged') await refreshGamepads();
      return null;
    });
    refreshGamepads();
  }

  Future<void> refreshGamepads() async {
    try {
      final list = await _channel.invokeListMethod<Map>('listGamepads') ?? const [];
      gamepads.assignAll(list.map((m) => Gamepad(
            id: (m['id'] as num).toInt(),
            name: '${m['name']}',
            external: m['external'] as bool?,
            keyboard: m['keyboard'] as bool? ?? false,
          )));
      if (!canAssign) capturing.value = null;
    } on MissingPluginException {
      gamepads.clear();
      capturing.value = null;
    } on PlatformException {
      gamepads.clear();
      capturing.value = null;
    }
  }

  /// Returns true to stop the event (capture and test modes).
  bool _onKey(KeyEvent e) {
    final id = e.logicalKey.keyId;
    if (e is KeyDownEvent) {
      pressed.add(id);
      lastKey.value = id;
      final b = capturing.value;
      if (b != null) {
        // L2 / R2 belong to the emulator: keep waiting for another key.
        if (ControlsMapping.isReserved(id)) return true;
        capturing.value = null;
        _save(mapping.value.assign(b, id));
        return true;
      }
    } else if (e is KeyUpEvent) {
      pressed.remove(id);
    }
    return testing.value;
  }

  /// Buttons can only be reassigned with a controller (built-in or USB /
  /// Bluetooth) or a physical keyboard connected: the on-screen touch
  /// controls of one-screen phones have no keys to assign.
  bool get canAssign => gamepads.isNotEmpty;

  void capture(SnesButton b) {
    if (!canAssign) return;
    capturing.value = capturing.value == b ? null : b;
  }

  void cancelCapture() => capturing.value = null;

  void resetToDefaults() => useLayout(ControlsMapping.defaults);

  void useLayout(ControlsMapping m) {
    capturing.value = null;
    _save(m);
  }

  bool isPressed(SnesButton b) {
    final key = mapping.value.keys[b];
    return key != null && pressed.contains(key);
  }

  void _save(ControlsMapping m) {
    mapping.value = m;
    _write({...m.toJson(), _layoutKey: 1});
  }

  @override
  void onClose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.onClose();
  }
}
