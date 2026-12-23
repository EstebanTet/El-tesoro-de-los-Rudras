import 'dart:io';
import 'dart:typed_data';

import 'package:dsnes/bottom/panel_scale.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/rudra/rudra_bag.dart';
import 'package:dsnes/profiles/rudra/rudra_battle.dart';
import 'package:dsnes/profiles/rudra/rudra_face.dart';
import 'package:dsnes/profiles/rudra/rudra_journal.dart';
import 'package:dsnes/profiles/rudra/rudra_map.dart';
import 'package:dsnes/profiles/rudra/rudra_mantras.dart';
import 'package:dsnes/profiles/rudra/rudra_music.dart';
import 'package:dsnes/profiles/rudra/rudra_orders.dart';
import 'package:dsnes/profiles/rudra/rudra_panel.dart';
import 'package:dsnes/profiles/rudra/rudra_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  test('party: only marked slots, none before a game is loaded', () {
    expect(RudraPanel.party(const {}), isEmpty);
    expect(RudraPanel.party(const {'slot_flags.0': 128, 'slot_flags.1': 0, 'slot_flags.2': 128}), [0, 2]);
  });

  test('party: the noise the console starts with is nobody', () {
    const noise = {'slot_flags.0': 128, 'level.0': 212, 'hp.0': 65535, 'hp_max.0': 65535};
    expect(RudraPanel.party(noise), isEmpty);
    expect(RudraPanel.party({...noise, 'level.0': 1, 'hp.0': 37, 'hp_max.0': 37}), [0]);
  });

  for (final locale in AppLocales.supported) {
    testWidgets('full party and mantra guide fit, $locale', (tester) async {
      tester.view.physicalSize = const Size(1080, 1240);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
      final values = <String, int?>{
        'money': 999999,
        for (var i = 0; i < 4; i++) ...{
          'slot_flags.$i': 128, 'level.$i': 99, 'to_next.$i': 65535, 'hp.$i': 999, 'hp_max.$i': 999,
          'mp.$i': 255, 'mp_max.$i': 255, 'attack.$i': 255, 'defence.$i': 255, 'magic_defence.$i': 255, 'strength.$i': 99, 'agility.$i': 99, 'speed.$i': 99, 'spirit.$i': 99,
        },
      };
      await tester.pumpWidget(GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: AppLocales.fallback,
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(body: RudraPanel(values: values)),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('999999 Ragu'), findsOneWidget);
      expect(find.text('999 / 999'), findsWidgets);
      await tester.tap(find.byType(Tab).at(2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('SERE'), findsOneWidget);
    });
  }

  test('map: only whole answers are maps, and the picture can be left out', () {
    Uint8List bytes(List<int> head, {int extra = 0}) {
      final b = Uint8List(28 + head.last * 2 + extra);
      for (final (i, v) in head.indexed) {
        ByteData.sublistView(b).setInt32(i * 4, v, Endian.little);
      }
      for (var i = 0; i < head.last * 2; i++) {
        b[28 + i] = i;
      }
      return b;
    }

    expect(RudraMapData.parse(null), isNull);
    expect(RudraMapData.parse(Uint8List(28)), isNull);
    expect(RudraMapData.parse(bytes([1, 3, 2, 1, 1, 0, 0], extra: 99)), isNull);
    final map = RudraMapData.parse(bytes([4, 3, 2, 2, 1, 1, 2], extra: 3 * 2 * 256))!;
    expect((map.version, map.width, map.height, map.at, map.inside), (4, 3, 2, const Offset(2.5, 1.5), true));
    expect(map.places, const [Offset(0.5, 1.5), Offset(2.5, 3.5)]);
    expect(map.pixels, hasLength(1536));
    final same = RudraMapData.parse(bytes([4, 3, 2, -1, -1, 0, 0]))!;
    expect((same.at, same.pixels), (null, null));
  });

  test('battle: weaknesses go both ways, and the strongest mantra comes first', () {
    expect([for (final b in [1, 2, 4, 8, 16, 32, 0]) rudraWeakness(b)], [2, 1, 8, 4, 32, 16, 0]);
    expect(RudraBattle.parse(''), isNull);
    expect(RudraBattle.parse(null), isNull);
    final b = RudraBattle.parse('e\tBrusty\t2\t9\t30\t2\t0\nm\t1\tIG\t1\t10\t1\t0\t\nm\t2\tTOU\t4\t99\t1\t0\t\n'
        'm\t3\tIGNA\t1\t10\t2\t1\t\nm\t4\tIGREI\t1\t26\t4\t1\t\nm\t5\tIG\t1\t10\t1\t0\t\n')!;
    expect(b.against(b.enemies.single).map((m) => m.name), ['IGREI', 'IG', 'IGNA']);
  });

  test('bag: things, what is worn and mantras; a half line is nothing', () {
    final bag = RudraBag.parse('o\t232\t5\tHierba Medic.\tCura.\nq\t0\t2\tArmad.Pilas\t\nq\t0\t9\tX\t\no\t3\n'
        'm\t3\tLEF\t0\t20\t2\t0\tRecupera PV.\nd\t4\nc\t0\tSion\tCazador\t0\n');
    expect(bag.readable, isTrue);
    expect(bag.items.single.count, 5);
    expect(bag.items.single.used, isTrue);
    expect(bag.worn.single.name, 'Armad.Pilas');
    expect((bag.mantras.single.label, bag.mantras.single.about), ('LEF', 'Recupera PV.'));
    expect((bag.days, bag.people[0]!.name, bag.people[0]!.kind), (4, 'Sion', 'Cazador'));
    expect(RudraBag.parse('x\n').readable, isFalse);
    expect(RudraBag.parse(null).items, isEmpty);
  });

  testWidgets('things carried and worn, with what they do', (tester) async {
    const channel = MethodChannel('test/bag');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (call) async => call.method == 'battle'
            ? 'o\t1\t2\tAspirade\tUn sable.\no\t232\t5\tHierba Medic.\tRecupera 50 PV.\nq\t0\t0\tEphirade\t\nd\t3\nc\t0\tSion\tCazador\t0\n'
                'm\t1\tIG\t1\t10\t1\t0\tDaño: Fuego.\n' : null);
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(
          body: RudraPanel(values: const {'slot_flags.0': 128}, channel: channel)),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.textContaining('Ephirade', findRichText: true), findsOneWidget);
    expect(find.textContaining('Sion', findRichText: true), findsOneWidget);
    expect(find.text('Días pasados: 3'), findsOneWidget);
    await tester.tap(find.byType(Tab).at(1));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Recupera 50 PV.'), findsOneWidget);
    expect(find.text('×5'), findsOneWidget);
    expect(find.text('Equipo sin usar'), findsOneWidget);
    await tester.tap(find.byType(Tab).at(2));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Daño: Fuego. · Un objetivo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the battle opens by itself and goes back when it ends', (tester) async {
    const channel = MethodChannel('test/battle');
    var battle = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (call) async => call.method == 'battle' ? battle : null);
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {}, channel: channel)),
    ));
    Future<void> pass() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await pass();
    expect(find.text('Débil contra'), findsNothing);
    battle = 'e\tRandigel\t25\t224\t255\t32\t0\nm\t1\tIG\t1\t10\t1\t0\t\n';
    await pass();
    expect(find.text('Randigel'), findsOneWidget);
    expect(find.text('224 / 255'), findsOneWidget);
    expect(find.text('Luz'), findsOneWidget);
    expect(find.text('Aún no tienes ningún mantra de este elemento.'), findsOneWidget);
    battle = '';
    await pass();
    expect(find.text('Randigel'), findsNothing);
    expect(find.textContaining('Aquí verás la vida'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('soundtrack: plays, steps and stops through the emulator', (tester) async {
    const channel = MethodChannel('test/emu');
    var song = -1;
    final asked = <int>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'stage') return [song, -1, 0];
      song = (call.arguments as Map)['song'] as int;
      asked.add(song);
      return true;
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: const Scaffold(body: RudraMusic(channel: channel)),
    ));
    await tester.tap(find.text('Tema 2'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    expect(asked, [2, 3, 2, -1]);
    expect(rudraSongs, isNot(contains(0x2E)));
    await tester.pumpWidget(const SizedBox());
  });

  test('journal: places, dialogues and mantras; the same version is the same one', () {
    const before = RudraJournal();
    const text = '3\nw\t1\tRuinas de Rulne\tPlanta 2\np\t41\t28\tRuinas de Rulne\nd\t4\t5\t1\t\nd\t9\t9\t0\tBar\n'
        't\tRuinas de Rulne\t\tHuey: ¡Sion!\x1fVen.\nt\t\t\tHora: las 3. Sí: ya\nm\tLEF\t0\t20\t2\t0\tCura.\nh\tIGNA\nzz\n';
    final j = RudraJournal.parse(text, before);
    expect((j.version, j.inside, j.place, j.entrances.single.$2), (3, true, 'Ruinas de Rulne · Planta 2', 'Ruinas de Rulne'));
    expect([for (final d in j.doors) (d.outside, d.name)], [(true, ''), (false, 'Bar')]);
    expect(j.said.first.turns, [('Huey', '¡Sion!\nVen.')]);
    expect(const RudraSaid('', 'Se oye algo.\nRostam: ¿Qué...?\nHuey: ¡Sion! Mira: ahí.\nVen.\n¡Eh, oye: ven!').turns,
        [(null, 'Se oye algo.'), ('Rostam', '¿Qué...?'), ('Huey', '¡Sion! Mira: ahí.\nVen.\n¡Eh, oye: ven!')]);
    expect((j.mantras.single.name, j.heard.single), ('LEF', 'IGNA'));
    expect(RudraJournal.parse('3\n', j), same(j));
    expect(RudraJournal.parse('', j), same(j));
    expect(RudraJournal.parse(null, j), same(j));
  });

  testWidgets('dialogues stay in their tab, and the last one with the party', (tester) async {
    const channel = MethodChannel('test/said');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => switch (call.method) {
          'journal' => '1\nw\t1\tKarn\t\nt\tKarn\t\tHuey: Primero.\nt\tKarn\t\tSion: Luego.\n',
          'battle' => 'c\t0\tSion\tCazador\t0\n',
          _ => null,
        });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {'slot_flags.0': 128}, channel: channel)),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Karn'), findsOneWidget);
    expect(find.textContaining('Luego.', findRichText: true), findsOneWidget);
    expect(find.textContaining('Primero.', findRichText: true), findsNothing);
    await tester.tap(find.textContaining('Luego.', findRichText: true));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.textContaining('Primero.', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('orders of the battle by touch, following the game', (tester) async {
    const channel = MethodChannel('test/orders');
    final asked = <Object?>[];
    var phase = 'k\t1\t0\t0\t0\n';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'hand' || call.method == 'autoBattle') asked.add(call.arguments);
      return call.method == 'battle'
          ? 'o\t232\t8\tHierba\t\no\t244\t1\tAgua\t\nr\t232\t4\nb\t0\t244\nb\t5\t232\nc\t0\tSion\tCazador\t0\n'
              'e\tLugal\t2\t9\t30\t2\t1\n$phase'
          : null;
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {}, channel: channel)),
    ));
    Future<void> pass() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await pass();
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Objeto'));
    phase = 'k\t3\t0\t0\t0\n';
    await pass();
    expect(find.text('×12'), findsOneWidget);
    await tester.tap(find.text('Hierba'));
    await tester.tap(find.text('Atrás'));
    phase = 'k\t5\t0\t0\t1\n';
    await pass();
    await tester.tap(find.text('Lugal').first);
    expect(asked, [
      {'on': true},
      {'phase': 1, 'row': 2, 'page': 0},
      {'phase': 3, 'row': 1, 'page': 1},
      {'phase': 0, 'row': 0, 'page': 0},
      {'phase': 5, 'row': 1, 'page': 1},
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the battle\'s buttons say what each thing does', (tester) async {
    const bag = 'o\t232\t8\tHierba\tRecupera PV.\nb\t0\t232\nc\t0\tSion\tCazador\t0\n'
        'm\t1\tIG\t1\t10\t4\t0\tDaño: Fuego.  \nm\t2\tLEF\t0\t10\t3\t1\tRecupera PV.  \nm\t3\tAQU\t2\t10\t4\t0\t\n'
        'e\tLugal\t2\t9\t30\t2\t1\n';
    var figures = '';
    Future<void> at(int phase) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('es', 'ES'),
          home: Scaffold(
            body: RudraOrders(
              order: RudraOrder(phase, 0, 0, 0),
              bag: RudraBag.parse('$bag$figures'),
              battle: RudraBattle.parse(bag)!,
              channel: const MethodChannel('test/does'),
            ),
          ),
        ));
    }

    await at(RudraOrder.mantras);
    expect(find.text('Daño: Fuego · Un objetivo'), findsOneWidget);
    expect(find.text('Recupera PV · Todos los objetivos'), findsOneWidget);
    expect(find.text('Agua · Un objetivo'), findsOneWidget);
    expect(find.text('Eficaz contra Lugal'), findsOneWidget);
    await at(RudraOrder.things);
    expect(find.text('Recupera PV.'), findsOneWidget);
    await at(RudraOrder.target);
    expect(find.text('Débil contra Fuego'), findsOneWidget);
    expect(find.text('9 / 30'), findsOneWidget);
    figures = 'n\n';
    await at(RudraOrder.target);
    expect(find.text('9 / 30'), findsNothing);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, .3);
    for (var i = 0; i < RudraFace.painted; i++) {
      expect(File('assets/faces/$i.webp').existsSync(), isTrue);
    }
  });

  testWidgets('a mantra is written with the keyboard, in capitals, and the answer is told', (tester) async {
    const channel = MethodChannel('test/writer');
    final asked = <Object?>[];
    var answer = 1;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.arguments);
      return answer;
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: const Scaffold(body: RudraWriter(channel: channel, latin: true)),
    ));
    await tester.enterText(find.byType(TextField), 'lef na2');
    await tester.tap(find.text('Escribir'));
    await tester.pump();
    await tester.pump();
    expect(asked, [{'word': 'LEFNA'}]);
    expect(find.text('LEFNA escrito.'), findsOneWidget);
    answer = 2;
    await tester.enterText(find.byType(TextField), 'LEF');
    await tester.tap(find.text('Escribir'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ya tienes LEF.'), findsOneWidget);
  });

  test('those alike share a colour, and each enemy has its drawing', () {
    const text = 'm\t1\tLEF\t0\t20\t3\t0\tRecupera PV.\t64\ne\tLugal\t2\t19\t30\t2\t1\np\t5\t7\np\t0\t3';
    expect(rudraTone(RudraMantra.parse(text).single.tone)?.$1, 'rudra_cure');
    expect(RudraBag.parse('o\t232\t8\tHierba\t\t64').items.single.tone, 64);
    expect(RudraBattle.parse(text)?.enemies.single.art, 7);
    expect(RudraBattle.parse(text)?.party[0], 3);
  });

  test('the panel fits every screen', () {
    // The AYN Thor and a phone lying down: as they are.
    expect(PanelScale.factor(const Size(735, 640), 100), 1);
    expect(PanelScale.factor(const Size(851, 392), 100), 1);
    for (final s in const [Size(427, 320), Size(320, 240), Size(411, 731), Size(432, 432), Size(540, 720), Size(1920, 1200)]) {
      final k = PanelScale.factor(s, 100);
      expect(s.width * k, inInclusiveRange(540, 1300), reason: '$s');
      expect(s.height * k, greaterThanOrEqualTo(440), reason: '$s');
      // Bigger letters, up to where it stops fitting.
      expect(PanelScale.factor(s, 160), lessThanOrEqualTo(k));
      expect(s.width * PanelScale.factor(s, 160), greaterThanOrEqualTo(479.9), reason: '$s');
    }
  });

  testWidgets('the life of the enemies and their weaknesses are revealed or not, each by itself', (tester) async {
    const text = 'e\tLugal\t2\t19\t30\t2\t1';
    expect((RudraBag.parse(text).life, RudraBag.parse(text).weakness), (true, true));
    expect((RudraBag.parse('$text\nv').life, RudraBag.parse('$text\nw').weakness), (false, false));
    final asked = <String>[];
    Future<void> show(RudraBattle? battle, bool life, bool weakness) async {
      await tester.pumpWidget(GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('es', 'ES'),
        home: Scaffold(body: RudraBattleView(battle: battle, life: life, weakness: weakness,
            onLife: (on) => asked.add('life $on'), onWeakness: (on) => asked.add('weakness $on'))),
      ));
      await tester.pump(const Duration(seconds: 1));
    }
    await show(RudraBattle.parse(text), true, false);
    expect(find.text('19 / 30'), findsOneWidget);
    expect(find.text('Fuego'), findsNothing);
    await show(RudraBattle.parse(text), false, true);
    expect(find.text('19 / 30'), findsNothing);
    expect(find.text('Fuego'), findsOneWidget);
    // Also out of battle, before it can spoil anything.
    await show(null, false, true);
    await tester.tap(find.text('Barras de vida'));
    await tester.tap(find.byType(Checkbox).last);
    expect(asked, ['life true', 'weakness false']);
  });

  test('there is a painted face for each class, in WebP: the virtual Android did not open them in PNG', () {
    for (var i = 0; i < RudraFace.painted; i++) {
      final file = File('assets/faces/$i.webp').readAsBytesSync();
      expect(String.fromCharCodes(file.sublist(8, 12)), 'WEBP', reason: 'face $i');
    }
  });
}
