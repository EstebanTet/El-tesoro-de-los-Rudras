import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// "Open with" must offer DSnes for SNES ROMs only, not for APKs, PDFs or any other file.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final filters = RegExp(r'<intent-filter>.*?</intent-filter>', dotAll: true)
      .allMatches(manifest)
      .map((m) => m[0]!)
      .where((f) => f.contains('android.intent.action.VIEW'))
      .toList();

  test('every VIEW filter is limited to SNES ROMs', () {
    expect(filters, isNotEmpty);
    for (final filter in filters) {
      final types = RegExp(r'mimeType="([^"]+)"').allMatches(filter).map((m) => m[1]!);
      final paths = RegExp(r'pathPattern="([^"]+)"').allMatches(filter).map((m) => m[1]!);
      final onlySnesTypes = types.isNotEmpty && types.every((t) => t.contains('snes'));
      // Android ignores the paths of a filter without a host.
      final onlySnesNames = filter.contains('android:host="*"') &&
          paths.isNotEmpty &&
          paths.every((p) => RegExp(r'\.(sfc|smc)$', caseSensitive: false).hasMatch(p));
      expect(onlySnesTypes || onlySnesNames, isTrue, reason: filter);
    }
  });
}
