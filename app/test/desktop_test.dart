import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsnes/desktop/backup.dart';
import 'package:dsnes/desktop/choices.dart';
import 'package:dsnes/desktop/pad.dart';
import 'package:dsnes/desktop/rom.dart';
import 'package:dsnes/desktop/shell.dart';
import 'package:dsnes/desktop/store.dart';
import 'package:dsnes/desktop/zip.dart';
import 'package:dsnes/profiles/rudra/rudra_own_parts.dart';
import 'package:dsnes/desktop/game.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  test('the pieces of mantras the player keeps are there the next time', () async {
    final at = Directory.systemTemp.createTempSync('rudras');
    addTearDown(() => at.deleteSync(recursive: true));
    final usual = RudraOwnParts.usual;
    addTearDown(() => RudraOwnParts.usual = usual);
    Game(Places.at(at.path));
    final first = RudraOwnParts();
    await first.load();
    first
      ..add(0, 'ES')
      ..add(2, 'IRI')
      ..add(2, 'LUS')
      ..remove(2, 'LUS');
    Game(Places.at(at.path));  // the app, opened again
    final then = RudraOwnParts();
    await then.load();
    expect(then.all, [['ES'], [], ['IRI']]);
  });

  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('rudras'));
  tearDown(() => temp.deleteSync(recursive: true));

  group('buttons', () {
    test('each one does its thing', () {
      final pad = Pad(PadMap.from({}));
      expect(pad.held(PadKey.a | PadKey.stickLeft), {Act.a, Act.left});
      expect(pad.held(PadKey.r3), {Act.panel});
    });

    test('a combination leaves its buttons out until they are released', () {
      final pad = Pad(PadMap.from({'panel': PadKey.view | PadKey.a}));
      expect(pad.held(PadKey.view), {Act.select});
      expect(pad.held(PadKey.view | PadKey.a), {Act.panel});
      expect(pad.held(PadKey.a), isEmpty);
      expect(pad.held(0), isEmpty);
      expect(pad.held(PadKey.a), {Act.a});
    });

    test('taking a button gives back the one there was', () {
      final map = PadMap.from({})..assign(Act.panel, PadKey.l2);
      expect(map.keys[Act.panel], PadKey.l2);
      expect(map.keys[Act.pause], PadKey.r3);
      expect(PadMap.from(jsonDecode(jsonEncode(map.toJson())) as Map<String, dynamic>).keys[Act.pause], PadKey.r3);
    });

    test('by letter or by place', () {
      final map = PadMap.from({})..setByPlace(true);
      expect(map.byPlace, isTrue);
      expect(Pad(map).held(PadKey.b), {Act.a});
    });
  });

  group('zip', () {
    test('there and back, and unzip reads it', () {
      final files = {'manifest.json': bytes('{}'), 'saves/ñ [es].srm': Uint8List(8192), 'states/a': Uint8List.fromList(List.generate(70000, (i) => i * i & 255))};
      final zip = Zip.pack(files);
      expect(Zip.open(zip), files);
      final file = File('${temp.path}/a.zip')..writeAsBytesSync(zip);
      expect(Process.runSync('unzip', ['-t', file.path]).exitCode, 0);
    });

    test('a damaged one is not taken', () {
      final zip = Zip.pack({'a': bytes('hello hello hello hello')});
      zip[34] ^= 0xFF;
      expect(() => Zip.open(zip), throwsFormatException);
      expect(() => Zip.open(Uint8List(10)), throwsFormatException);
    });
  });

  test('IPS: bytes, a run and a longer ROM', () {
    final patch = [...ascii.encode('PATCH'), 0, 0, 1, 0, 2, 7, 8, 0, 0, 5, 0, 0, 0, 3, 9, ...ascii.encode('EOF')];
    expect(RomPatch.apply(Uint8List(4), Uint8List.fromList(patch)), [0, 7, 8, 0, 0, 9, 9, 9]);
    expect(() => RomPatch.apply(Uint8List(4), Uint8List.fromList(patch.sublist(0, 9))), throwsFormatException);
  });

  group('copies', () {
    Places places(String name) => Places.at('${temp.path}/$name');

    test('what one makes, the other takes', () {
      final a = places('a'), b = places('b');
      File('${a.saves}/Rudra no Hihou [es].srm').writeAsBytesSync(Uint8List(8192)..[3] = 7);
      File('${a.states}/Rudra no Hihou [es].exit').writeAsStringSync('state');
      File('${a.states}/half.tmp').writeAsStringSync('no');
      final files = Backup.open(Backup.make(a, version: '1.8.6', language: Language.es));
      expect(Backup.language(files), Language.es);
      expect(files.keys.any((k) => k.contains('tmp')), isFalse);
      Backup.restore(b, files);
      expect(File('${b.saves}/Rudra no Hihou [es].srm').readAsBytesSync()[3], 7);
      expect(File('${b.states}/Rudra no Hihou [es].exit').readAsStringSync(), 'state');
    });

    test('the language of one from Android', () {
      expect(Backup.language({'manifest.json': bytes('{}'), 'settings/GetStorage.gs': bytes(r'{"config":"{\"gameLanguage\":\"en\"}"}')}), Language.en);
      expect(Backup.language({'manifest.json': bytes('{}'), 'saves/Rudra no Hihou [ja].srm': bytes('')}), Language.ja);
    });

    test('nothing goes out of its folder', () {
      final zip = Zip.pack({'manifest.json': bytes('{"app":"DSnes"}'), 'saves/../../x': bytes('x'), 'saves/..': bytes('x')});
      final files = Backup.open(Uint8List.fromList([...ascii.encode('DSNESBK'), 1, 0, ...zip]));
      expect(files.keys, ['manifest.json']);
    });
  });

  test('a save of another emulator', () {
    final save = Uint8List(8192)..[0] = 1;
    expect(SaveFile.problem(SaveFile.of(Uint8List(32768)..setAll(0, save))), isNull);
    expect(SaveFile.problem(Uint8List(8192)), 'emu_savefile_empty');
    expect(SaveFile.problem(Uint8List(100)), 'emu_savefile_wrong');
  });

  test('cheats, all of them', () {
    expect(Cheat.parse('7E001002+C02DFA:D0>80'), [0x10, 2, 0xC02DFA, 0xD080]);
    expect(Cheat.parse('00001002'), isNull);
    final file = File('android/app/src/main/assets/cheats/rudra.json');
    expect(Cheat.load(file).length, ((jsonDecode(file.readAsStringSync()) as Map)['cheats'] as List).length);
  });

  test('every filter is there', () {
    for (final (_, _, file) in filters.skip(1)) {
      expect(File('android/app/src/main/assets/shaders/$file').existsSync(), isTrue, reason: file);
    }
  });

  test('versions with something for Linux', () {
    String answer(String file) => jsonEncode({
          'tag_name': 'v1.9.0', 'html_url': 'https://x', 'body': '**En breve:** Cosas.\n**In short:** Things.',
          'assets': [{'name': file}],
        });
    expect(Release.parse(answer('Rudras.apk'), 'es'), isNull);
    expect(Release.parse(answer('Rudras.AppImage'), 'es')?.news, 'Cosas.');
    expect(Release.newer('1.10.0', '1.9.9'), isTrue);
    expect(Release.newer('1.8.6', '1.8.6'), isFalse);
  });

  test('what is chosen is kept', () {
    final file = File('${temp.path}/s.json');
    Store(file).set('speed', 3);
    expect(Store(file).get('speed', 1), 3);
    file.writeAsStringSync('{');
    expect(Store(file).get('speed', 1), 1);
    bool? where(bool? value) => value;
    expect(where(Store(file).get('never', true)), true, reason: 'asked for from where null fits');
  });
}
