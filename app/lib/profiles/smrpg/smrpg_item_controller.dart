import 'dart:async';

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/memory/in_app_emu_source.dart';
import '../profile_engine.dart';
import 'smrpg_item_use.dart';

/// Uses recovery items from the bottom screen: reads the current WRAM
/// block from the in-app emulator, works out the new bytes
/// ([smrpgUseItem]) and has the emulator write them before its next frame.
/// Never with RetroArch (no writes there, and hardcore achievements forbid
/// them) and never in battle (the battle keeps its own copy of HP).
class SmrpgItemController extends GetxController {
  SmrpgItemController({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu');

  final MethodChannel _channel;

  /// Translation key of the last result, shown under the inventory.
  final message = RxnString();
  final busy = false.obs;

  /// How long a result stays on screen.
  static const messageTime = Duration(seconds: 4);
  Timer? _clear;

  void _show(String key) {
    message.value = key;
    _clear?.cancel();
    _clear = Timer(messageTime, () => message.value = null);
  }

  @override
  void onClose() {
    _clear?.cancel();
    super.onClose();
  }

  /// `battle` in the profile ($7E3021): 1 in a battle, 0 on the field.
  static const battleFlag = 0x7E3021;

  /// True while the game runs in DSnes' own emulator.
  bool get inAppEmulator {
    if (!Get.isRegistered<ProfileEngine>()) return false;
    return Get.find<ProfileEngine>().source?.readMethod == InAppEmuSource.method;
  }

  Future<void> use(int itemId, List<int> targets) async {
    if (busy.value || !inAppEmulator) return;
    busy.value = true;
    try {
      // Checked again right before writing: a battle may have started while
      // the ally dialog was open. Items are never used in battle.
      final flag = await _channel.invokeMethod<Uint8List>('readWram', {
        'offset': battleFlag - 0x7E0000,
        'length': 1,
      });
      if (flag == null || flag.isEmpty || flag[0] != 0) {
        _show('smrpg_use_in_battle');
        return;
      }
      final block = await _channel.invokeMethod<Uint8List>('readWram', {
        'offset': SmrpgBlock.offset,
        'length': SmrpgBlock.length,
      });
      final patches = block == null
          ? null
          : smrpgUseItem(block, itemId, targets);
      if (patches == null) {
        _show('smrpg_use_no_effect');
        return;
      }
      final ok =
          await _channel.invokeMethod<bool>('writeWram', {
            'patches': [
              for (final p in patches) {'offset': p.offset, 'bytes': p.bytes},
            ],
          }) ??
          false;
      _show(ok ? 'smrpg_use_done' : 'smrpg_use_failed');
    } on PlatformException {
      _show('smrpg_use_failed');
    } finally {
      busy.value = false;
    }
  }
}
