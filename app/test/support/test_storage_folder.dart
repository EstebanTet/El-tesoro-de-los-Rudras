import 'dart:io';

import 'package:flutter/services.dart';

/// Answers path_provider with a folder that belongs to one test, because `flutter test` runs the
/// files in parallel and GetStorage fails on a box file another process has locked.
class TestStorageFolder {
  const TestStorageFolder._();

  static Future<String> Function(MethodCall) handler() {
    final path = Directory.systemTemp.createTempSync('dsnes_test_').path;
    return (_) async => path;
  }
}
