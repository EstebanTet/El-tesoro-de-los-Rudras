import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/storage_box_names.dart';
import 'support/storage_test_files.dart';

/*
 * `flutter test` runs the files in parallel, and GetStorage takes an exclusive lock that does not
 * wait on `<name>.gs`, in the folder path_provider returns. Files that get the same folder fail
 * at random with "lock failed ... errno = 35 (11 on Linux)", when they open a box or write to it
 * at the same time. These tests stage that moment: another process holds the lock of every box
 * in the system temp folder, and each file that opens a box has to pass anyway, which it only
 * does with a folder of its own.
 */
void main() {
  late Directory folder;
  late Process holder;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('dsnes_lock_');
    holder = await Process.start(
      'dart',
      ['test/support/hold_storage_lock.dart', folder.path, ...StorageBoxNames.inApp()],
    );
    await holder.stdout.transform(utf8.decoder).firstWhere((line) => line.contains('held'));
  });

  tearDown(() {
    holder.kill();
    folder.deleteSync(recursive: true);
  });

  test('the held lock really blocks another process, so the scenario is valid', () async {
    final box = await File('${folder.path}/GetStorage.gs').open(mode: FileMode.append);
    addTearDown(box.close);

    expect(box.lock, throwsA(isA<FileSystemException>()));
  });

  test('every file that opens a GetStorage box passes while another process holds the locks',
      () async {
    final files = StorageTestFiles.all(except: 'storage_lock_conflict_test.dart');
    expect(files, isNotEmpty);

    final run = await Process.start(
      'flutter',
      ['test', ...files],
      environment: {'TMPDIR': folder.path, 'TMP': folder.path, 'TEMP': folder.path},
    );
    final output = StringBuffer();
    run.stdout.transform(utf8.decoder).listen(output.write);
    run.stderr.transform(utf8.decoder).listen(output.write);
    final exitCode = await run.exitCode.timeout(const Duration(minutes: 2), onTimeout: () {
      run.kill();
      return -1;
    });

    expect(exitCode, 0, reason: output.toString());
  }, timeout: const Timeout(Duration(minutes: 3)));
}
