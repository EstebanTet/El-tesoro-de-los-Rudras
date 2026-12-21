import 'package:dsnes/core/backup_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.sebappz.dsnes/backup');

  test('summary from the native manifest map', () {
    final s = BackupSummary.fromMap(const {
      'appVersion': '0.4.3',
      'created': 1765650000000,
      'saves': 3,
      'states': 5,
      'settings': 4,
    });
    expect((s.appVersion, s.saves, s.states, s.settings), ('0.4.3', 3, 5, 4));
    expect(s.created, DateTime.fromMillisecondsSinceEpoch(1765650000000));
    expect(BackupSummary.fromMap(const {}).created, isNull);
  });

  test('auto folder label from the tree URI', () {
    const f = AutoBackupFolder(
      uri:
          'content://com.android.externalstorage.documents/tree/primary%3ABackups%2FDSnes',
    );
    expect(f.label, 'Backups/DSnes');
    expect(const AutoBackupFolder().label, isNull);
  });

  test('native errors map to known codes', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'inspect') {
            throw PlatformException(
              code: call.arguments['password'] == null
                  ? 'needs_password'
                  : 'weird',
            );
          }
          if (call.method == 'export')
            return {'saves': 2, 'states': 1, 'settings': 4};
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    const b = BackupBridge();
    await expectLater(
      b.inspect('u'),
      throwsA(
        isA<BackupException>().having((e) => e.code, 'code', 'needs_password'),
      ),
    );
    await expectLater(
      b.inspect('u', password: 'x'),
      throwsA(isA<BackupException>().having((e) => e.code, 'code', 'failed')),
    );
    expect(await b.export(), {'saves': 2, 'states': 1, 'settings': 4});
  });
}
