import 'dart:io';

/*
 * Plays the part of another test file that is using GetStorage: it takes the exclusive lock of
 * the box files `<folder>/<name>.gs` and keeps it. The folder is the first argument and the box
 * names are the rest. It is a separate process because the lock only conflicts between
 * processes, never inside one. Each box starts with content, as it has after the first run:
 * opening it only reads, so the file that writes is the one that fails, in seconds, instead of
 * waiting on an initial write.
 */
Future<void> main(List<String> arguments) async {
  final folder = arguments.first;
  for (final name in arguments.skip(1)) {
    final file = File('$folder/$name.gs')..writeAsStringSync('{}');
    final box = await file.open(mode: FileMode.append);
    await box.lock();
  }
  stdout.writeln('held');
  await Future<void>.delayed(const Duration(minutes: 5));
}
