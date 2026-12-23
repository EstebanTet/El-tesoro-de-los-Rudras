import 'dart:io';

import 'package:dsnes/i18n/app_translations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final keys = AppTranslations().keys;

  test('the five languages are registered', () {
    expect(keys.keys.toSet(), {'en_US', 'es_ES', 'fr_FR', 'pt_BR', 'ja_JP'});
  });

  test('every language has exactly the same keys', () {
    final reference = keys['en_US']!.keys.toSet();
    for (final entry in keys.entries) {
      final k = entry.value.keys.toSet();
      expect(k.difference(reference), isEmpty,
          reason: '${entry.key} has keys missing in en_US');
      expect(reference.difference(k), isEmpty,
          reason: '${entry.key} is missing keys');
    }
  });

  test('placeholders match across languages', () {
    final param = RegExp(r'@\w+');
    for (final key in keys['en_US']!.keys) {
      final expected = param.allMatches(keys['en_US']![key]!).map((m) => m[0]).toSet();
      for (final entry in keys.entries) {
        final got = param.allMatches(entry.value[key]!).map((m) => m[0]).toSet();
        expect(got, expected, reason: '${entry.key}.$key');
      }
    }
  });

  test('no placeholder is a prefix of another in the same string', () {
    // GetX trParams does plain replaceAll in map order: '@h' would eat '@hz'.
    final param = RegExp(r'@\w+');
    for (final entry in keys['en_US']!.entries) {
      final names = param.allMatches(entry.value).map((m) => m[0]!).toSet();
      for (final a in names) {
        for (final b in names) {
          expect(a != b && b.startsWith(a), isFalse,
              reason: '${entry.key}: $a is a prefix of $b');
        }
      }
    }
  });

  test('every key used in lib/ exists', () {
    final used = <String>{};
    final pattern = RegExp(r"'([a-z0-9_]+)'\s*\.tr");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      used.addAll(pattern.allMatches(f.readAsStringSync()).map((m) => m[1]!));
    }
    final missing = used.difference(keys['en_US']!.keys.toSet());
    expect(missing, isEmpty);
  });

  test('locale resolution falls back to English', () {
    expect(AppLocales.resolve(const Locale('es', 'MX')), const Locale('es', 'ES'));
    expect(AppLocales.resolve(const Locale('pt', 'PT')), const Locale('pt', 'BR'));
    expect(AppLocales.resolve(const Locale('fr', 'CA')), const Locale('fr', 'FR'));
    expect(AppLocales.resolve(const Locale('de', 'DE')), AppLocales.fallback);
    expect(AppLocales.resolve(null), AppLocales.fallback);
    expect(AppLocales.fromTag('es_ES'), const Locale('es', 'ES'));
    expect(AppLocales.fromTag('garbage'), AppLocales.fallback);
  });
}
