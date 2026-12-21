import 'package:flutter/services.dart';

import 'memory_source.dart';

/// [MemorySource] for DSnes' own emulator (bsnes in `EmulatorActivity`).
///
/// Reads work RAM straight from the core through `com.sebappz.dsnes/emu`
/// (native `EmuNative`), with no network. Readable: WRAM (`$7E0000-$7FFFFF`
/// and its mirror at `$0000-$1FFF` in banks `$00-$3F` / `$80-$BF`) and, in
/// SA-1 games, the chip's I-RAM (`$3000-$37FF` in the same banks).
class InAppEmuSource implements MemorySource {
  InAppEmuSource({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.sebappz.dsnes/emu');

  final MethodChannel _channel;
  String? _lastError;

  static const _wramSize = 0x20000;
  static const _iramSize = 0x800;

  /// [readMethod] of this source, to tell when the game runs in DSnes.
  static const method = 'DSnes (bsnes)';

  @override
  String get readMethod => method;

  @override
  String? get lastError => _lastError;

  @override
  Future<String?> version() async {
    final s = await status();
    return s.hasContent ? 'DSnes bsnes' : null;
  }

  @override
  Future<CoreStatus> status() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('status');
      final state = m?['state'] as int? ?? 0;
      if (state == 0) return const CoreStatus(state: CoreState.contentless);
      return CoreStatus(
        state: state == 2 ? CoreState.paused : CoreState.playing,
        system: 'super_nes',
        gameName: m?['gameName'] as String?,
        crc32: m?['crc32'] as int?,
      );
    } on PlatformException catch (e) {
      _lastError = e.message ?? e.code;
      return CoreStatus.unknown;
    } on MissingPluginException {
      return CoreStatus.unknown;
    }
  }

  /// Offset into WRAM for a bus [address], or null outside WRAM.
  static int? wramOffset(int address) {
    if (address >= 0x7E0000 && address <= 0x7FFFFF) return address - 0x7E0000;
    final low = address & 0xFFFF;
    if (_isLowBank(address) && low < 0x2000) return low;
    return null;
  }

  /// Offset into the SA-1's I-RAM for a bus [address], or null outside it.
  static int? iramOffset(int address) {
    final low = address & 0xFFFF;
    if (!_isLowBank(address) || low < 0x3000 || low >= 0x3000 + _iramSize) {
      return null;
    }
    return low - 0x3000;
  }

  static bool _isLowBank(int address) {
    final bank = (address >> 16) & 0xFF;
    return bank <= 0x3F || (bank >= 0x80 && bank <= 0xBF);
  }

  @override
  Future<Uint8List?> read(int address, int length) async {
    final wram = wramOffset(address);
    final offset = wram ?? iramOffset(address);
    if (offset == null) {
      _lastError = 'not WRAM or I-RAM: \$${address.toRadixString(16)}';
      return null;
    }
    final n = length.clamp(0, (wram != null ? _wramSize : _iramSize) - offset);
    try {
      final data = await _channel.invokeMethod<Uint8List>(
        wram != null ? 'readWram' : 'readIram',
        {'offset': offset, 'length': n},
      );
      _lastError = data == null ? 'no game' : null;
      return data;
    } on PlatformException catch (e) {
      _lastError = e.message ?? e.code;
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  void dispose() {}
}

/// Uses the in-app emulator while it runs a game, RetroArch otherwise.
class AutoMemorySource implements MemorySource {
  AutoMemorySource(this.inApp, this.fallback);

  final MemorySource inApp;
  final MemorySource fallback;
  bool _useInApp = false;

  MemorySource get _current => _useInApp ? inApp : fallback;

  @override
  Future<String?> version() async {
    final s = await inApp.status();
    _useInApp = s.hasContent;
    return _useInApp ? inApp.version() : fallback.version();
  }

  @override
  Future<CoreStatus> status() => _current.status();

  @override
  Future<Uint8List?> read(int address, int length) => _current.read(address, length);

  @override
  String get readMethod => _current.readMethod;

  @override
  String? get lastError => _current.lastError;

  @override
  void dispose() {
    inApp.dispose();
    fallback.dispose();
  }
}
