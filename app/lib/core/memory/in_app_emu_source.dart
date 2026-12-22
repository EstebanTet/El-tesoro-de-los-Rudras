import 'package:flutter/services.dart';

import 'memory_source.dart';

/// [MemorySource] of the emulator that runs the game (`EmulatorActivity`).
///
/// Reads work RAM straight from the core through `com.sebappz.dsnes/emu`
/// (native `EmuNative`): `$7E0000-$7FFFFF` and its mirror at `$0000-$1FFF` in
/// banks `$00-$3F` / `$80-$BF`.
class InAppEmuSource implements MemorySource {
  InAppEmuSource({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu');

  final MethodChannel _channel;

  static const _wramSize = 0x20000;

  @override
  Future<CoreStatus> status() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('status');
      final state = m?['state'] as int? ?? 0;
      if (state == 0) return const CoreStatus(state: CoreState.contentless);
      return CoreStatus(
        state: state == 2 ? CoreState.paused : CoreState.playing,
        gameName: m?['gameName'] as String?,
        crc32: m?['crc32'] as int?,
      );
    } on PlatformException {
      return CoreStatus.unknown;
    } on MissingPluginException {
      return CoreStatus.unknown;
    }
  }

  /// Offset into WRAM for a bus [address], or null outside WRAM.
  static int? wramOffset(int address) {
    if (address >= 0x7E0000 && address <= 0x7FFFFF) return address - 0x7E0000;
    final low = address & 0xFFFF;
    final bank = (address >> 16) & 0xFF;
    final lowBank = bank <= 0x3F || (bank >= 0x80 && bank <= 0xBF);
    return lowBank && low < 0x2000 ? low : null;
  }

  @override
  Future<Uint8List?> read(int address, int length) async {
    final offset = wramOffset(address);
    if (offset == null) return null;
    try {
      return await _channel.invokeMethod<Uint8List>(
        'readWram',
        {'offset': offset, 'length': length.clamp(0, _wramSize - offset)},
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
