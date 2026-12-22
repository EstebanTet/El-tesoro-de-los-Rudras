import 'dart:typed_data';

/// Where the game's memory comes from: the built-in emulator, or a test.
///
/// Addresses are SNES bus addresses: WRAM is `$7E0000-$7FFFFF`.
abstract class MemorySource {
  /// What is running right now.
  Future<CoreStatus> status();

  /// Reads [length] bytes at [address]. Returns null on error.
  /// May return fewer bytes than asked when the region ends.
  Future<Uint8List?> read(int address, int length);
}

enum CoreState { unknown, contentless, playing, paused }

class CoreStatus {
  const CoreStatus({required this.state, this.gameName, this.crc32});

  static const unknown = CoreStatus(state: CoreState.unknown);

  final CoreState state;

  /// ROM file name without extension.
  final String? gameName;
  final int? crc32;

  bool get hasContent => state == CoreState.playing || state == CoreState.paused;

  @override
  bool operator ==(Object other) =>
      other is CoreStatus &&
      other.state == state &&
      other.gameName == gameName &&
      other.crc32 == crc32;

  @override
  int get hashCode => Object.hash(state, gameName, crc32);
}
