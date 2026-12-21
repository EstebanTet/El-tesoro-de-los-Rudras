import 'dart:io';

/// Every GetStorage box the app can open: the default one plus each `storageName` in `lib/`.
class StorageBoxNames {
  const StorageBoxNames._();

  static const String defaultBox = 'GetStorage';

  static final RegExp _declaration = RegExp(r"storageName\s*=\s*'([^']+)'");

  static List<String> inApp() {
    final names = <String>{defaultBox};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final match in _declaration.allMatches(file.readAsStringSync())) {
        names.add(match.group(1)!);
      }
    }
    return names.toList()..sort();
  }
}
