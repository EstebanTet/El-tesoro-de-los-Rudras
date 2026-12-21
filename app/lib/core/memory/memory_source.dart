import 'dart:typed_data';

import 'retroarch_protocol.dart';

export 'retroarch_protocol.dart' show CoreStatus, CoreState;

/// Where game memory comes from.
///
/// Phase 1 implements it over RetroArch network commands
/// ([RetroArchUdpSource]). A future in-app libretro core (NDK + FFI) only has
/// to implement this interface; profiles never talk to RetroArch directly.
///
/// Addresses are SNES bus addresses: WRAM is `$7E0000-$7FFFFF`.
abstract class MemorySource {
  /// Version string of the backend, or null when it does not answer.
  Future<String?> version();

  /// What is running right now.
  Future<CoreStatus> status();

  /// Reads [length] bytes at [address]. Returns null on error or timeout.
  /// May return fewer bytes than asked when the region ends.
  Future<Uint8List?> read(int address, int length);

  /// Human-readable name of the read method in use (for the DEV screen).
  String get readMethod;

  /// Last error message, if the last call failed.
  String? get lastError;

  void dispose();
}
