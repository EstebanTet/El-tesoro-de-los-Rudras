import 'dart:typed_data';

/// Pure parsing of RetroArch network command replies (no I/O, unit-tested).
///
/// Verified against RetroArch's `command.c` at two points in history,
/// because the format changed after the last stable release:
///
/// * v1.22.2 (latest stable when written):
///   - `VERSION`     -> `1.22.2\n`
///   - `GET_STATUS`  -> `GET_STATUS PLAYING super_nes,<basename>,crc32=<hex>\n`
///                      (`crc32=%lx`: lowercase, NOT zero padded)
///                   -> `GET_STATUS CONTENTLESS` (no newline)
///   - `READ_CORE_MEMORY <hexaddr> <decimal n>` (one range only)
///                   -> `READ_CORE_MEMORY <hexaddr> XX XX ...\n` (may return
///                      fewer bytes than asked, silently clamped to the region)
///                   -> `READ_CORE_MEMORY <hexaddr> -1 no memory map defined\n`
///                      (or `no descriptor for address`, `no data for descriptor`)
///                   -> malformed request: no reply at all (timeout).
///   - `READ_CORE_RAM <hexaddr> <n>` -> same shape, `-1` when no achievement
///     memory is at the address (needs achievements loaded for the game).
///
/// * master (late 2026):
///   - `GET_STATUS` no longer carries `,crc32=...`.
///   - `READ_CORE_MEMORY` accepts several `<addr> <n>` pairs (one reply line
///     each) and may add a `TRUNCATED <n>` line.
///   - Bad requests answer `<NAME> ERROR <reason>`.
///
/// The parser accepts every one of these shapes. Requests we send stay in the
/// common subset (one range per request) so both versions work.
class RetroArchProtocol {
  RetroArchProtocol._();

  static String readMemoryRequest(int address, int length) =>
      'READ_CORE_MEMORY ${address.toRadixString(16)} $length';

  static String readRamRequest(int address, int length) =>
      'READ_CORE_RAM ${address.toRadixString(16)} $length';

  static String? parseVersion(String reply) {
    final line = reply.trim();
    if (line.isEmpty || line.contains('ERROR')) return null;
    // A version is digits and dots, maybe with a suffix ("1.22.2-git").
    return RegExp(r'^\d+(\.\d+)*').hasMatch(line) ? line : null;
  }

  static CoreStatus parseStatus(String reply) {
    final line = reply.trim();
    if (!line.startsWith('GET_STATUS')) return CoreStatus.unknown;
    final body = line.substring('GET_STATUS'.length).trim();
    if (body.isEmpty || body.startsWith('ERROR')) return CoreStatus.unknown;
    if (body.startsWith('CONTENTLESS')) {
      return const CoreStatus(state: CoreState.contentless);
    }

    final space = body.indexOf(' ');
    final stateWord = space < 0 ? body : body.substring(0, space);
    final state = switch (stateWord) {
      'PLAYING' => CoreState.playing,
      'PAUSED' => CoreState.paused,
      _ => CoreState.unknown,
    };
    if (space < 0) return CoreStatus(state: state);

    var rest = body.substring(space + 1);
    int? crc;
    // The game name may contain commas, so the crc is taken from the end.
    final crcAt = rest.lastIndexOf(',crc32=');
    if (crcAt >= 0) {
      crc = int.tryParse(rest.substring(crcAt + 7).trim(), radix: 16);
      rest = rest.substring(0, crcAt);
    }
    final comma = rest.indexOf(',');
    final system = comma < 0 ? rest : rest.substring(0, comma);
    final game = comma < 0 ? null : rest.substring(comma + 1);
    return CoreStatus(
      state: state,
      system: system.isEmpty ? null : system,
      gameName: (game == null || game.isEmpty || game == 'UNKNOWN') ? null : game,
      crc32: crc,
    );
  }

  /// Parses a `READ_CORE_MEMORY` / `READ_CORE_RAM` reply for [address].
  static ReadResult parseRead(String reply, String command, int address) {
    for (final raw in reply.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || !line.startsWith(command)) continue;
      final parts = line.substring(command.length).trim().split(RegExp(r'\s+'));
      if (parts.isEmpty) continue;
      if (parts.first == 'ERROR') {
        return ReadResult.error(parts.skip(1).join(' '));
      }
      final addr = int.tryParse(parts.first, radix: 16);
      if (addr != address) continue; // stale reply for another request
      if (parts.length >= 2 && parts[1] == '-1') {
        return ReadResult.error(parts.skip(2).join(' ').ifEmpty('-1'));
      }
      final bytes = <int>[];
      for (final p in parts.skip(1)) {
        final b = int.tryParse(p, radix: 16);
        if (b == null || b < 0 || b > 0xff) break;
        bytes.add(b);
      }
      return ReadResult.ok(Uint8List.fromList(bytes));
    }
    return ReadResult.error('unexpected reply');
  }

  /// Whether [reply] answers [command] for [address] (to drop stale datagrams).
  static bool isReplyFor(String reply, String command, int? address) {
    final line = reply.trimLeft();
    if (!line.startsWith(command)) return false;
    if (address == null) return true;
    final parts = line.substring(command.length).trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return false;
    if (parts.first == 'ERROR') return true;
    return int.tryParse(parts.first, radix: 16) == address;
  }
}

enum CoreState { unknown, contentless, playing, paused }

class CoreStatus {
  const CoreStatus({
    required this.state,
    this.system,
    this.gameName,
    this.crc32,
  });

  static const unknown = CoreStatus(state: CoreState.unknown);

  final CoreState state;
  final String? system;
  final String? gameName;
  final int? crc32;

  bool get hasContent => state == CoreState.playing || state == CoreState.paused;

  String? get crc32Hex => crc32?.toRadixString(16).padLeft(8, '0');

  @override
  bool operator ==(Object other) =>
      other is CoreStatus &&
      other.state == state &&
      other.system == system &&
      other.gameName == gameName &&
      other.crc32 == crc32;

  @override
  int get hashCode => Object.hash(state, system, gameName, crc32);
}

class ReadResult {
  const ReadResult.ok(Uint8List this.bytes) : error = null;
  const ReadResult.error(String this.error) : bytes = null;

  final Uint8List? bytes;
  final String? error;

  bool get isOk => bytes != null;
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
