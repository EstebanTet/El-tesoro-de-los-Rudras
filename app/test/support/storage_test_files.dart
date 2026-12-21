import 'dart:io';

/// The test files that open a GetStorage box, found by the call and not by a list, so a file
/// added later is covered without anyone remembering to register it.
class StorageTestFiles {
  const StorageTestFiles._();

  static const String _usage = 'GetStorage.init';

  static List<String> all({required String except}) {
    return Directory('test')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('_test.dart'))
        .where((file) => !file.path.endsWith(except))
        .where((file) => file.readAsStringSync().contains(_usage))
        .map((file) => file.path)
        .toList()
      ..sort();
  }
}
