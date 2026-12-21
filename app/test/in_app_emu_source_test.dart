import 'package:dsnes/core/memory/in_app_emu_source.dart';
import 'package:dsnes/core/memory/memory_source.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements MemorySource {
  _Fake(this.name, this.state);
  final String name;
  CoreState state;
  @override
  Future<String?> version() async => name;
  @override
  Future<CoreStatus> status() async => CoreStatus(state: state, gameName: name);
  @override
  Future<Uint8List?> read(int address, int length) async => Uint8List.fromList([name.length]);
  @override
  String get readMethod => name;
  @override
  String? get lastError => null;
  @override
  void dispose() {}
}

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

  test('bus addresses map to SA-1 I-RAM offsets', () {
    expect(InAppEmuSource.iramOffset(0x003032), 0x32);
    expect(InAppEmuSource.iramOffset(0x8037FF), 0x7FF);
    expect(InAppEmuSource.iramOffset(0x003800), isNull);
    expect(InAppEmuSource.iramOffset(0x002FFF), isNull);
    expect(InAppEmuSource.iramOffset(0x7E3032), isNull); // WRAM
    expect(InAppEmuSource.iramOffset(0x403032), isNull); // BW-RAM
  });

  test('auto source prefers the in-app emulator while it plays', () async {
    final inApp = _Fake('dsnes', CoreState.contentless);
    final auto = AutoMemorySource(inApp, _Fake('ra', CoreState.playing));
    expect(await auto.version(), 'ra');
    expect((await auto.status()).gameName, 'ra');
    inApp.state = CoreState.playing;
    expect(await auto.version(), 'dsnes');
    expect((await auto.status()).gameName, 'dsnes');
    expect(auto.readMethod, 'dsnes');
  });

  test('in-app source decodes status and reads via the channel', () async {
    const channel = MethodChannel('test/emu');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'status') {
        return {'state': 1, 'gameName': 'Donkey Kong Country 2', 'crc32': 0x12345678};
      }
      return Uint8List.fromList([1, 2, 3]);
    });
    final src = InAppEmuSource(channel: channel);
    final s = await src.status();
    expect(s.state, CoreState.playing);
    expect(s.gameName, 'Donkey Kong Country 2');
    expect(s.crc32, 0x12345678);
    expect(await src.read(0x7E0010, 3), [1, 2, 3]);
    expect(calls.last.arguments, {'offset': 0x10, 'length': 3});
    expect(calls.last.method, 'readWram');
    expect(await src.read(0x003032, 6), [1, 2, 3]);
    expect(calls.last.method, 'readIram');
    expect(calls.last.arguments, {'offset': 0x32, 'length': 6});
    expect(await src.read(0x700000, 3), isNull);
  });
}
