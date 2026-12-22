import 'package:dsnes/core/memory/in_app_emu_source.dart';
import 'package:dsnes/core/memory/memory_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bus addresses map to WRAM offsets', () {
    expect(InAppEmuSource.wramOffset(0x7E0000), 0);
    expect(InAppEmuSource.wramOffset(0x7FFFFF), 0x1FFFF);
    expect(InAppEmuSource.wramOffset(0x001FFF), 0x1FFF);
    expect(InAppEmuSource.wramOffset(0x800100), 0x100);
    expect(InAppEmuSource.wramOffset(0x002000), isNull);
    expect(InAppEmuSource.wramOffset(0x700000), isNull); // SRAM
    expect(InAppEmuSource.wramOffset(0x400000), isNull);
  });

  test('in-app source decodes status and reads via the channel', () async {
    const channel = MethodChannel('test/emu');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'status') {
        return {'state': 1, 'gameName': 'Rudra no Hihou', 'crc32': 0x12345678};
      }
      return Uint8List.fromList([1, 2, 3]);
    });
    final src = InAppEmuSource(channel: channel);
    final s = await src.status();
    expect(s.state, CoreState.playing);
    expect(s.gameName, 'Rudra no Hihou');
    expect(s.crc32, 0x12345678);
    expect(await src.read(0x7E0010, 3), [1, 2, 3]);
    expect(calls.last.arguments, {'offset': 0x10, 'length': 3});
    expect(calls.last.method, 'readWram');
    expect(await src.read(0x700000, 3), isNull);
  });
}
