import 'package:dsnes/core/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings of earlier versions still open', () {
    final c = AppConfig.decode('{"host":"127.0.0.1","port":55355,"pollHz":12,"locale":"es_ES","hexStart":8257536,'
        '"devMode":true,"emulator":"retroarch","core":"snes9x","downloadCovers":true,"romTreeUri":"content://f",'
        '"romFolderPath":"/storage/emulated/0/SNES","romFolderLabel":"SNES","phoneLayout":"landscape"}');
    expect((c.pollHz, c.localeTag, c.romTreeUri, c.romFolderLabel, c.phoneLayout),
        (12, 'es_ES', 'content://f', 'SNES', PhoneLayout.landscape));
  });

  group('panel display', () {
    test('defaults to automatic and round-trips', () {
      expect(const AppConfig().panelDisplayId, AppConfig.autoPanelDisplay);
      final c = AppConfig.decode(const AppConfig(panelDisplayId: 4).encode());
      expect(c.panelDisplayId, 4);
    });

    test('0.3.0 swap switch maps to the main display', () {
      expect(AppConfig.fromJson({'swapScreens': true}).panelDisplayId,
          AppConfig.mainDisplay);
      expect(AppConfig.fromJson({'swapScreens': false}).panelDisplayId,
          AppConfig.autoPanelDisplay);
      // A saved choice wins over the old switch.
      expect(
          AppConfig.fromJson({'swapScreens': true, 'panelDisplayId': 3})
              .panelDisplayId,
          3);
    });
  });

  group('fast-forward sound', () {
    test('low by default, round-trips, unknown falls back', () {
      expect(const AppConfig().fastForwardSound, FastForwardSound.low);
      final c = const AppConfig().copyWith(fastForwardSound: FastForwardSound.mute);
      expect(AppConfig.decode(c.encodeForStorage()).fastForwardSound,
          FastForwardSound.mute);
      expect(AppConfig.fromJson({'fastForwardSound': 'bogus'}).fastForwardSound,
          FastForwardSound.low);
    });

    test('volume the emulator gets', () {
      expect(FastForwardSound.normal.volume, 100);
      expect(FastForwardSound.low.volume, 30);
      expect(FastForwardSound.mute.volume, 0);
    });
  });

  test('the menus follow the game unless the player fixes a language', () {
    const c = AppConfig(localeTag: 'fr_FR');
    expect(c.menuTag, 'fr_FR');
    expect(c.copyWith(gameLanguage: 'en').menuTag, 'en_US');
    expect(c.copyWith(gameLanguage: 'es').menuTag, 'es_ES');
    expect(c.copyWith(gameLanguage: 'ja').menuTag, 'ja_JP');
    final fixed = AppConfig.decode(c.copyWith(gameLanguage: 'es', followGame: false).encode());
    expect((fixed.menuTag, fixed.gameLanguage), ('fr_FR', 'es'));
  });

  test('a language of the game fixed before 1.5.3 no longer holds the panel back', () {
    AppConfig saved(String locale) => AppConfig.fromJson({'locale': locale, 'followGame': false, 'gameLanguage': 'en'});
    expect(saved('es_ES').menuTag, 'en_US');
    expect(saved('fr_FR').menuTag, 'fr_FR');
    final again = AppConfig.decode(saved('es_ES').copyWith(followGame: false).encode());
    expect(again.menuTag, 'es_ES');
  });
}
