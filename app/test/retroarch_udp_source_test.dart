import 'dart:convert';
import 'dart:io';

import 'package:dsnes/core/memory/retroarch_protocol.dart';
import 'package:dsnes/core/memory/retroarch_udp_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minimal stand-in for RetroArch's UDP command interface, replying in the
/// v1.22.2 format. With [hasMemoryMap] false it behaves like a core without a
/// memory map, so READ_CORE_MEMORY fails and READ_CORE_RAM must be used.
/// [noMapReply] is RetroArch's reason for that failure.
Future<RawDatagramSocket> fakeRetroArch(
    {bool hasMemoryMap = true, String noMapReply = 'no memory map defined'}) async {
  final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((e) {
    if (e != RawSocketEvent.read) return;
    final dg = s.receive();
    if (dg == null) return;
    final line = utf8.decode(dg.data).trim();
    final parts = line.split(' ');
    String? reply;
    switch (parts.first) {
      case 'VERSION':
        reply = '1.22.2\n';
      case 'GET_STATUS':
        reply = 'GET_STATUS PLAYING super_nes,Test Game (USA),crc32=1a2b3c\n';
      case 'READ_CORE_MEMORY':
        final addr = int.parse(parts[1], radix: 16);
        final n = int.parse(parts[2]);
        reply = hasMemoryMap
            ? 'READ_CORE_MEMORY ${parts[1]}${List.generate(n, (i) => ' ${((addr + i) & 0xff).toRadixString(16).padLeft(2, '0').toUpperCase()}').join()}\n'
            : 'READ_CORE_MEMORY ${parts[1]} -1 $noMapReply\n';
      case 'READ_CORE_RAM':
        final n = int.parse(parts[2]);
        reply = 'READ_CORE_RAM ${parts[1]}${' AA' * n}\n';
    }
    if (reply != null) s.send(utf8.encode(reply), dg.address, dg.port);
  });
  return s;
}

void main() {
  test('version, status and chunked reads', () async {
    final server = await fakeRetroArch();
    final src = RetroArchUdpSource(host: '127.0.0.1', port: server.port);
    expect(await src.version(), '1.22.2');
    final st = await src.status();
    expect(st.state, CoreState.playing);
    expect(st.crc32, 0x1a2b3c);
    final data = await src.read(0x7E00F0, 1500); // > maxReadLength: 2 requests
    expect(data!.length, 1500);
    expect(data[0], 0xF0);
    expect(data[1024], (0x7E00F0 + 1024) & 0xff);
    expect(src.readMethod, 'READ_CORE_MEMORY');
    src.dispose();
    server.close();
  });

  test('falls back to READ_CORE_RAM without a memory map', () async {
    final server = await fakeRetroArch(hasMemoryMap: false);
    final src = RetroArchUdpSource(host: '127.0.0.1', port: server.port);
    final data = await src.read(0x7E0100, 4);
    expect(data, [0xAA, 0xAA, 0xAA, 0xAA]);
    expect(src.readMethod, 'READ_CORE_RAM');
    src.dispose();
    server.close();
  });

  test('falls back to READ_CORE_RAM when the map leaves WRAM out', () async {
    // Snes9x with an SA-1 game (SMRPG, #45).
    final server = await fakeRetroArch(
        hasMemoryMap: false, noMapReply: 'no descriptor for address');
    final src = RetroArchUdpSource(host: '127.0.0.1', port: server.port);
    final data = await src.read(0x7E3021, 2);
    expect(data, [0xAA, 0xAA]);
    expect(src.readMethod, 'READ_CORE_RAM');
    src.dispose();
    server.close();
  });

  test('timeout when nothing listens', () async {
    final src = RetroArchUdpSource(host: '127.0.0.1', port: 9);
    expect(await src.version(), isNull);
    expect(src.lastError, isNotNull);
    src.dispose();
  });
}
