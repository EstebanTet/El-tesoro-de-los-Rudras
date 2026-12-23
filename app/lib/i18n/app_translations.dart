import 'dart:ui';

import 'package:get/get.dart';

import 'en_us.dart';
import 'es_es.dart';
import 'fr_fr.dart';
import 'ja_jp.dart';
import 'pt_br.dart';

class AppTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
    'en_US': enUS,
    'es_ES': esES,
    'fr_FR': frFR,
    'pt_BR': ptBR,
    'ja_JP': jaJP,
  };
}

class AppLocales {
  AppLocales._();

  static const fallback = Locale('en', 'US');

  static const supported = <Locale>[
    Locale('en', 'US'),
    Locale('es', 'ES'),
    Locale('fr', 'FR'),
    Locale('pt', 'BR'),
    Locale('ja', 'JP'),
  ];

  /// Translation key with each language's own name.
  static const nameKeys = {
    'en_US': 'lang_en',
    'es_ES': 'lang_es',
    'fr_FR': 'lang_fr',
    'pt_BR': 'lang_pt',
    'ja_JP': 'lang_ja',
  };

  static String tagOf(Locale l) => '${l.languageCode}_${l.countryCode}';

  /// Maps any locale (device or saved) to one of [supported], by language.
  /// es_MX -> es_ES, pt_PT -> pt_BR, de_DE -> en_US.
  static Locale resolve(Locale? locale) {
    if (locale == null) return fallback;
    for (final s in supported) {
      if (s.languageCode == locale.languageCode) return s;
    }
    return fallback;
  }

  static Locale fromTag(String? tag) {
    if (tag == null || tag.isEmpty) return fallback;
    final parts = tag.split(RegExp('[_-]'));
    return resolve(Locale(parts[0], parts.length > 1 ? parts[1] : null));
  }
}
