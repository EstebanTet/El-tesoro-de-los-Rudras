import 'dart:convert';
import 'dart:io';

import 'store.dart';

/// Changes that make playing easier: Comforts.kt. `code` is its name there.
enum Comfort {
  moreItems('MORE_ITEMS', 'emu_comfort_items'),
  moreMantras('MORE_MANTRAS', 'emu_comfort_mantras'),
  autoBattle('AUTO_BATTLE', 'emu_comfort_battle'),
  run('RUN', 'emu_comfort_run', true),
  autosave('AUTOSAVE', 'emu_comfort_save', true),
  townMap('TOWN_MAP', 'emu_comfort_town', true),
  recap('RECAP', 'emu_comfort_recap', true),
  enemyLife('ENEMY_LIFE', 'emu_comfort_foe_life', true),
  enemyWeakness('ENEMY_WEAKNESS', 'emu_comfort_foe_weak', true),
  enemyNumbers('ENEMY_NUMBERS', 'emu_comfort_numbers', true);

  const Comfort(this.code, this.label, [this.usual = false]);
  final String code, label;
  final bool usual;

  bool on(Store store) => store.get(code, usual);
}

const textSpeeds = ['emu_text_original', 'emu_text_fast', 'emu_text_very_fast', 'emu_text_at_once'];
const mostSpeed = 3;

/// Colours of the game's windows: WindowColors.kt. The first one is the game's own.
const insideColors = [
  ('emu_color_blue', 0x180873), ('emu_color_red', 0x6A1220), ('emu_color_green', 0x0E4A24), ('emu_color_violet', 0x4A1A62),
  ('emu_color_teal', 0x0C4450), ('emu_color_brown', 0x4A2E14), ('emu_color_grey', 0x3A3E4A), ('emu_color_black', 0x141418),
];
const letterColors = [
  ('emu_color_white', 0xDEDEDE), ('emu_color_cream', 0xF8E8B0), ('emu_color_gold', 0xF8D858), ('emu_color_orange', 0xF8B870),
  ('emu_color_pink', 0xF8B0C8), ('emu_color_lime', 0x90E8A0), ('emu_color_sky', 0x98DCF8),
];

/// Ways of drawing the picture: kind, name and file in shaders/ (ShaderStore.kt).
const filters = [
  ('none', '', ''),
  ('light', '', 'rudra/luz.slangp'),
  ('pixel', 'Sharp bilinear', 'pixel-art-scaling/sharp-bilinear.slangp'),
  ('pixel', 'Pixel AA', 'pixel-art-scaling/pixel_aa.slangp'),
  ('crt', 'zfast CRT', 'crt/zfast-crt.slangp'),
  ('crt', 'CRT easymode', 'crt/crt-easymode.slangp'),
  ('crt', 'CRT beans', 'crt/crt-beans-fast.slangp'),
  ('crt', 'CRT nobody', 'crt/crt-nobody.slangp'),
  ('smooth', 'ScaleFX', 'edge-smoothing/scalefx/scalefx.slangp'),
  ('smooth', '4xBRZ', 'edge-smoothing/xbrz/4xbrz-linear.slangp'),
  ('smooth', 'SMAA + bicubic', 'anti-aliasing/smaa-bicubic-sharp.slangp'),
  ('lcd', 'zfast LCD', 'handheld/zfast-lcd.slangp'),
  ('lcd', 'Dot', 'handheld/dot.slangp'),
  ('lcd', 'Authentic GBC', 'handheld/authentic_gbc_fast.slangp'),
];
const firstFilter = 'pixel-art-scaling/pixel_aa.slangp';

class Cheat {
  const Cheat(this.id, this.name, this.codes);
  final String id;
  final Map<String, String> name;

  /// Address and value, address and value...
  final List<int> codes;

  /// $C0:2DFA: a letter each frame, as with the button held.
  static const fastText = [0xC02DFA, 0xD080];

  static final _rom = RegExp(r'^([C-F][0-9A-F]{5}):((?:[0-9A-F]{2})+)>((?:[0-9A-F]{2})+)$');

  /// See Cheats.kt. Null if any is wrong.
  static List<int>? parse(String text) {
    final out = <int>[];
    for (final part in text.split('+').map((p) => p.trim())) {
      if (_rom.firstMatch(part) case final m?) {
        final old = m[2]!, now = m[3]!;
        if (old.length != now.length) return null;
        for (var i = 0; i < old.length; i += 2) {
          out.addAll([int.parse(m[1]!, radix: 16) + i ~/ 2, int.parse(old.substring(i, i + 2) + now.substring(i, i + 2), radix: 16)]);
        }
        continue;
      }
      final code = part.length == 8 ? int.tryParse(part, radix: 16) : null;
      if (code == null) return null;
      final at = (code >> 8) - 0x7E0000;
      if (at < 0 || at >= 0x20000) return null;
      out.addAll([at, code & 0xFF]);
    }
    return out;
  }

  static List<Cheat> load(File file) {
    if (!file.existsSync()) return const [];
    final all = (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>)['cheats'] as List<dynamic>;
    return [
      for (final c in all.cast<Map<String, dynamic>>())
        if (parse(c['code'] as String) case final codes?)
          Cheat(c['id'] as String, {'es': c['es'] as String, 'en': c['en'] as String}, codes),
    ];
  }
}
