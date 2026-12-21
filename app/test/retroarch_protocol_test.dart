import 'package:dsnes/core/memory/retroarch_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reply samples follow RetroArch command.c (v1.22.2 and master, late 2026).
void main() {
  group('VERSION', () {
    test('parses', () {
      expect(RetroArchProtocol.parseVersion('1.22.2\n'), '1.22.2');
    });
    test('rejects garbage', () {
      expect(RetroArchProtocol.parseVersion('GET_STATUS CONTENTLESS'), isNull);
      expect(RetroArchProtocol.parseVersion(''), isNull);
    });
  });

  group('GET_STATUS', () {
    test('stable format with crc32 (not zero padded)', () {
      final s = RetroArchProtocol.parseStatus(
          'GET_STATUS PLAYING super_nes,Donkey Kong Country 2 (USA),crc32=4e2d90\n');
      expect(s.state, CoreState.playing);
      expect(s.system, 'super_nes');
      expect(s.gameName, 'Donkey Kong Country 2 (USA)');
      expect(s.crc32, 0x4e2d90);
      expect(s.crc32Hex, '004e2d90');
    });

    test('master format without crc32, name with commas', () {
      final s = RetroArchProtocol.parseStatus(
          'GET_STATUS PAUSED super_nes,Game, The (USA, Europe)\n');
      expect(s.state, CoreState.paused);
      expect(s.gameName, 'Game, The (USA, Europe)');
      expect(s.crc32, isNull);
    });

    test('contentless and error', () {
      expect(RetroArchProtocol.parseStatus('GET_STATUS CONTENTLESS').state,
          CoreState.contentless);
      expect(RetroArchProtocol.parseStatus('GET_STATUS ERROR').state,
          CoreState.unknown);
      expect(RetroArchProtocol.parseStatus('nonsense').state, CoreState.unknown);
    });
  });

  group('READ_CORE_MEMORY', () {
    const cmd = 'READ_CORE_MEMORY';

    test('request format', () {
      expect(RetroArchProtocol.readMemoryRequest(0x7E0010, 16),
          'READ_CORE_MEMORY 7e0010 16');
    });

    test('bytes', () {
      final r = RetroArchProtocol.parseRead(
          'READ_CORE_MEMORY 7e0010 00 FF 1A\n', cmd, 0x7E0010);
      expect(r.isOk, isTrue);
      expect(r.bytes, [0x00, 0xFF, 0x1A]);
    });

    test('master TRUNCATED line is ignored', () {
      final r = RetroArchProtocol.parseRead(
          'READ_CORE_MEMORY 7ffffe 01 02\nTRUNCATED 2\n', cmd, 0x7FFFFE);
      expect(r.bytes, [1, 2]);
    });

    test('-1 with reason', () {
      final r = RetroArchProtocol.parseRead(
          'READ_CORE_MEMORY 7e0000 -1 no memory map defined\n', cmd, 0x7E0000);
      expect(r.isOk, isFalse);
      expect(r.error, 'no memory map defined');
    });

    test('bare -1', () {
      final r = RetroArchProtocol.parseRead('READ_CORE_RAM 10 -1\n', 'READ_CORE_RAM', 0x10);
      expect(r.isOk, isFalse);
      expect(r.error, '-1');
    });

    test('master ERROR line', () {
      final r = RetroArchProtocol.parseRead(
          'READ_CORE_MEMORY ERROR a byte count from 1 to 16384', cmd, 0);
      expect(r.isOk, isFalse);
      expect(r.error, contains('byte count'));
    });

    test('stale reply for another address is not accepted', () {
      expect(
          RetroArchProtocol.isReplyFor('READ_CORE_MEMORY 7e0000 00\n', cmd, 0x7E0100),
          isFalse);
      expect(
          RetroArchProtocol.isReplyFor('READ_CORE_MEMORY 7e0100 00\n', cmd, 0x7E0100),
          isTrue);
      expect(RetroArchProtocol.isReplyFor('1.22.2\n', cmd, 0x7E0100), isFalse);
    });
  });
}
