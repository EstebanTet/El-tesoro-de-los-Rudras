import 'package:dsnes/library/library_bridge.dart';
import 'package:dsnes/library/library_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.sebappz.dsnes/library');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('a private build has its game; the one that is shared has none', () async {
    expect(await const LibraryBridge().ownGame(), isNull);
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await const LibraryBridge().ownGame(), isNull);
    messenger.setMockMethodCallHandler(channel, (call) async => call.method != 'ownGame' ? null : {
      'name': 'Rudra no Hihou (Japan).sfc', 'ext': 'sfc', 'uri': 'file:///x.sfc', 'size': 4, 'innerName': null, 'isGame': true,
    });
    final game = await const LibraryBridge().ownGame();
    expect(game!.fileName, 'Rudra no Hihou (Japan).sfc');
    expect(LibraryController.pick([game]), game);
  });
}
