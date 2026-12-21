import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'memory_source.dart';
import 'retroarch_protocol.dart';

/// [MemorySource] over RetroArch's UDP network commands (default port 55355).
///
/// Requests are serialized: one datagram in flight at a time. Replies that do
/// not match the pending request (late answers to a timed-out request) are
/// dropped.
class RetroArchUdpSource implements MemorySource {
  RetroArchUdpSource({
    required this.host,
    this.port = 55355,
    this.timeout = const Duration(milliseconds: 250),
  });

  final String host;
  final int port;
  final Duration timeout;

  /// Largest single read. A reply is 3 chars per byte in one UDP datagram;
  /// RetroArch master caps at 16384, we stay far below.
  static const maxReadLength = 1024;

  /// SNES WRAM in RetroAchievements address space starts at 0 (= $7E0000).
  static const _wramBase = 0x7E0000;
  static const _wramSize = 0x20000;

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _sub;
  InternetAddress? _address;
  Completer<String>? _pending;
  bool Function(String reply)? _accepts;
  Future<void> _queue = Future.value();
  _ReadMode _mode = _ReadMode.coreMemory;
  String? _lastError;

  @override
  String get readMethod =>
      _mode == _ReadMode.coreMemory ? 'READ_CORE_MEMORY' : 'READ_CORE_RAM';

  @override
  String? get lastError => _lastError;

  Future<void> _ensureSocket() async {
    if (_socket != null) return;
    _address = InternetAddress.tryParse(host) ??
        (await InternetAddress.lookup(host)).first;
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _socket = socket;
    _sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = socket.receive();
      if (dg == null) return;
      final text = utf8.decode(dg.data, allowMalformed: true);
      final pending = _pending;
      if (pending != null && !pending.isCompleted && (_accepts?.call(text) ?? true)) {
        pending.complete(text);
      }
    });
  }

  /// Sends [command] and waits for a reply accepted by [accepts].
  Future<String?> _request(String command, bool Function(String) accepts) {
    final result = _queue.then((_) => _send(command, accepts));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<String?> _send(String command, bool Function(String) accepts) async {
    try {
      await _ensureSocket();
      final completer = Completer<String>();
      _pending = completer;
      _accepts = accepts;
      _socket!.send(utf8.encode('$command\n'), _address!, port);
      final reply = await completer.future.timeout(timeout);
      _lastError = null;
      return reply;
    } on TimeoutException {
      _lastError = 'timeout';
      return null;
    } catch (e) {
      _lastError = e.toString();
      _closeSocket();
      return null;
    } finally {
      _pending = null;
      _accepts = null;
    }
  }

  @override
  Future<String?> version() async {
    final reply = await _request('VERSION', (r) => RetroArchProtocol.parseVersion(r) != null);
    return reply == null ? null : RetroArchProtocol.parseVersion(reply);
  }

  @override
  Future<CoreStatus> status() async {
    final reply = await _request(
        'GET_STATUS', (r) => RetroArchProtocol.isReplyFor(r, 'GET_STATUS', null));
    return reply == null ? CoreStatus.unknown : RetroArchProtocol.parseStatus(reply);
  }

  @override
  Future<Uint8List?> read(int address, int length) async {
    if (length <= 0) return Uint8List(0);
    final out = BytesBuilder(copy: false);
    var offset = 0;
    while (offset < length) {
      final n = (length - offset).clamp(1, maxReadLength);
      final chunk = await _readChunk(address + offset, n);
      if (chunk == null) return offset == 0 ? null : out.takeBytes();
      out.add(chunk);
      offset += chunk.length;
      if (chunk.length < n) break; // region ended
    }
    return out.takeBytes();
  }

  Future<Uint8List?> _readChunk(int address, int length) async {
    if (_mode == _ReadMode.coreMemory) {
      final r = await _readWith('READ_CORE_MEMORY', address, length);
      if (r != null && r.isOk) return r.bytes;
      // A core without a memory map answers -1 here, and so does one whose
      // map leaves WRAM out (Snes9x with an SA-1 game such as SMRPG: "no
      // descriptor for address"); READ_CORE_RAM (the achievements address
      // space) may still work for WRAM.
      final error = r?.error ?? '';
      final noMap = error.contains('memory map') || error.contains('descriptor');
      if (noMap && _inWram(address, length)) {
        _mode = _ReadMode.coreRam;
      } else {
        return null;
      }
    }
    if (!_inWram(address, length)) {
      _lastError = 'READ_CORE_RAM fallback only covers WRAM';
      return null;
    }
    final r = await _readWith('READ_CORE_RAM', address - _wramBase, length);
    return (r != null && r.isOk) ? r.bytes : null;
  }

  Future<ReadResult?> _readWith(String command, int address, int length) async {
    final request = command == 'READ_CORE_MEMORY'
        ? RetroArchProtocol.readMemoryRequest(address, length)
        : RetroArchProtocol.readRamRequest(address, length);
    final reply = await _request(
        request, (r) => RetroArchProtocol.isReplyFor(r, command, address));
    if (reply == null) return null;
    final result = RetroArchProtocol.parseRead(reply, command, address);
    if (!result.isOk) _lastError = '$command: ${result.error}';
    return result;
  }

  static bool _inWram(int address, int length) =>
      address >= _wramBase && address + length <= _wramBase + _wramSize;

  void _closeSocket() {
    _sub?.cancel();
    _sub = null;
    _socket?.close();
    _socket = null;
  }

  @override
  void dispose() => _closeSocket();
}

enum _ReadMode { coreMemory, coreRam }
