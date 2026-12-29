import 'dart:io';
import 'dart:typed_data';

import 'package:dsnes/bottom/panel_scale.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/profiles/rudra/rudra_bag.dart';
import 'package:dsnes/profiles/rudra/rudra_battle.dart';
import 'package:dsnes/profiles/rudra/rudra_face.dart';
import 'package:dsnes/profiles/rudra/rudra_journal.dart';
import 'package:dsnes/profiles/rudra/rudra_map.dart';
import 'package:dsnes/profiles/rudra/rudra_maker.dart';
import 'package:dsnes/profiles/rudra/rudra_mantras.dart';
import 'package:dsnes/profiles/rudra/rudra_music.dart';
import 'package:dsnes/profiles/rudra/rudra_orders.dart';
import 'package:dsnes/profiles/rudra/rudra_own_parts.dart';
import 'package:dsnes/profiles/rudra/rudra_panel.dart';
import 'package:dsnes/profiles/rudra/rudra_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  test('mantras go by kinds, strongest first, and keep their place in the game', () {
    final all = RudraMantra.parse('m\t1\tIG\t1\t10\t1\t0\t\t1\t0\t1\t2\nm\t2\tKI\t0\t0\t9\t0\t\t0\nm\t3\tLEF\t0\t20\t2\t0\t\t64\t1\t2\t3\n'
        'm\t4\tIGTIO\t1\t80\t20\t0\t\t1\t0\t1\t9\nm\t5\tAQU\t2\t10\t1\t0\t\t2\t0\t1\t2\n');
    expect([for (final (tone, some) in rudraByTone(all)) (tone, [for (final m in some) m.number]).toString()],
        ['(64, [3])', '(1, [4, 1])', '(2, [5])', '(0, [2])']);
    expect(all.first.name, 'IG');
    // By what they do for each MP: IG gives 10, and IGTIO 4.
    expect([for (final (_, some) in rudraByTone(all, worth: true)) [for (final m in some) m.number]].toString(), '[[3], [1, 4], [5], [2]]');
  });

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
      final b = Uint8List(40 + head[6] * 2 + extra);
      for (final (i, v) in head.indexed) {
        ByteData.sublistView(b).setInt32(i * 4, v, Endian.little);
      }
      for (var i = 0; i < head[6] * 2; i++) {
        b[40 + i] = i;
      }
      return b;
    }

    expect(RudraMapData.parse(null), isNull);
    expect(RudraMapData.parse(Uint8List(40)), isNull);
    expect(RudraMapData.parse(bytes([1, 3, 2, 1, 1, 0, 0, 0, 0, 0], extra: 99)), isNull);
    final map = RudraMapData.parse(bytes([4, 3, 2, 2, 1, 1, 2, 1, 1, 0], extra: 3 * 2 * 256))!;
    expect((map.version, map.width, map.height, map.at, map.inside), (4, 3, 2, const Offset(2.5, 1.5), true));
    expect(map.places, const [Offset(0.5, 1.5), Offset(2.5, 3.5)]);
    expect((map.trip, map.goal), (1, const Offset(1.5, 0.5)));
    expect(map.pixels, hasLength(1536));
    final same = RudraMapData.parse(bytes([4, 3, 2, -1, -1, 0, 0, 0, 0, 0]))!;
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

  testWidgets('a face opens what is worn: it can be changed, and cures cast', (tester) async {
    const channel = MethodChannel('test/gear');
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'wear' || call.method == 'cast') asked.add('${call.method} ${call.arguments}');
      return switch (call.method) {
        'battle' => 'o\t3\t1\tSomation\tCorta plantas.\t0\no\t153\t2\tEscudo Negro\t\t0\n'
            'c\t0\tSion\tCazador\t0\nc\t1\tDune\tCazador\t1\nq\t0\t0\tAspirade\tUn sable.\t1\nq\t0\t2\tArmad.Pilas\t\t178\n'
            's\t0\t27\t12\t5\t7\t4\t11\t3\ns\t1\t15\t12\t5\t7\t4\t4\t2\n'
            'g\t0\t0\t0\t0\t15\t12\t5\t7\t4\t11\t3\ng\t0\t2\t0\t0\t27\t12\t5\t9\t4\t5\t2\n'
            'g\t0\t0\t3\t0\t41\t12\t5\t7\t4\t11\t3\ng\t0\t1\t153\t1\t27\t12\t5\t5\t4\t30\t11\n'
            'm\t1\tIG\t1\t10\t1\t0\tDaño.\t1\t0\nm\t3\tLEF\t0\t20\t2\t0\tRecupera PV.\t64\t1\nm\t4\tSOL\t0\t20\t3\t1\tRecupera PV.\t64\t1\n',
        'wear' || 'cast' => true,
        _ => null,
      };
    });
    tester.view.physicalSize = const Size(700, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(
          body: RudraPanel(channel: channel, values: const {
        'slot_flags.0': 128, 'slot_flags.1': 128, 'hp.0': 9, 'hp_max.0': 37, 'mp.0': 1, 'hp.1': 20, 'hp_max.1': 31, 'mp.1': 8,
      })),
    ));
    Future<void> wait() async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await wait();
    await tester.tap(find.byType(RudraFace).first);
    await wait();
    expect(find.text('Ataque +12'), findsOneWidget); // what the sword gives
    expect(find.text('Ataque 27 → 41'), findsOneWidget);
    expect(find.text('Quitar'), findsNothing); // a weapon can only be changed
    await tester.tap(find.text('Poner'));
    await wait();
    await tester.tap(find.text('Escudo'));
    await wait();
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Poner')).onPressed, isNull); // both hands
    await tester.tap(find.text('Armadura'));
    await wait();
    await tester.tap(find.text('Quitar'));
    await wait();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await wait();
    await tester.tap(find.byType(RudraFace).first);
    await wait();
    await tester.tap(find.text('LEF')); // Sion has no points for it
    await wait();
    expect(find.byType(SimpleDialog), findsNothing);
    await tester.tap(find.byType(RudraFace).last); // Dune has
    await wait();
    await tester.tap(find.text('IG')); // only in battle
    await wait();
    expect(find.byType(SimpleDialog), findsNothing);
    await tester.tap(find.text('LEF'));
    await wait();
    await tester.tap(find.descendant(of: find.byType(SimpleDialog), matching: find.text('Sion')));
    await wait();
    await tester.tap(find.text('SOL')); // for everyone: nothing to ask
    await wait();
    expect(asked, ['wear {a: 0, b: 0, c: 3}', 'wear {a: 0, b: 2, c: 0}', 'cast {a: 2, b: 1, c: 0}', 'cast {a: 3, b: 1, c: 1}']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the encyclopedia: the enemies met, by type, and the one touched', (tester) async {
    const channel = MethodChannel('test/beasts');
    final drawings = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'fighterArt') drawings.add((call.arguments as Map)['number']);
      return switch (call.method) {
        'journal' => '1\nw\t0\t\t\nb\t7\t1\t8388672\t1\tNagiya\tTorre\tPiso 2\nb\t3\t0\t2\t0\tRem\t\t\n'
            'b\t9\t2\t2\t0\tBanyan\tBosque\t\nb\t12\t0\t0\t0\tNagiya\t\t\n',
        'battle' => 'c\t0\tSion\tCazador\t0\n',
        _ => null,
      };
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: const Scaffold(body: RudraPanel(channel: channel, values: {})),
    ));
    Future<void> wait() async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await wait();
    await tester.tap(find.byType(Tab).at(2));
    await wait();
    await tester.tap(find.text('Bestiario'));
    await wait();
    expect(find.text('No muertos · 1'), findsOneWidget);
    expect(find.text('Plantas · 2'), findsOneWidget);
    expect(find.text('Débil contra'), findsNothing); // nothing told until one is touched
    await tester.tap(find.text('Nagiya'));
    await wait();
    expect(find.text('Nagiya'), findsNWidgets(3)); // its two forms, together
    expect(find.text('No muertos, Espíritus'), findsOneWidget);
    expect(find.text('Débil contra'), findsOneWidget);
    expect(find.text('Resiste'), findsOneWidget);
    expect(find.text('Torre · Piso 2'), findsOneWidget);
    expect(drawings, [-8]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the encyclopedia: the people met, by race, and the one touched', (tester) async {
    const channel = MethodChannel('test/cast');
    final drawings = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'fighterArt') drawings.add((call.arguments as Map)['number']);
      return switch (call.method) {
        'journal' => '1\nw\t0\t\t\nc\t0\t0\t1\tSion\t\t\t\t0\nc\t9\t-1\t1\tLolo\t\t\t\t0\n'
            'c\t15\t0\t1\tDoug\tCastillo\tPiso 1\tSion\t3\nc\t36\t1\t0\tAbilijer\tTorre\t\t\t0\n',
        'battle' => 'c\t0\tSion\tCazador\t0\n',
        _ => null,
      };
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: const Scaffold(body: RudraPanel(channel: channel, values: {})),
    ));
    Future<void> wait() async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await wait();
    await tester.tap(find.byType(Tab).at(2));
    await wait();
    await tester.tap(find.text('Personajes'));
    await wait();
    expect(find.text('Humanos · 2'), findsOneWidget);
    expect(find.text('Gigantes · 1'), findsOneWidget);
    expect(find.text('Raza desconocida · 1'), findsOneWidget);
    await tester.tap(find.text('Doug'));
    await wait();
    expect(find.text('Castillo · Piso 1'), findsOneWidget);
    expect(find.textContaining('rudra_who'), findsNothing);
    expect(find.text('rudra_who_15'.tr), findsOneWidget);
    expect(find.text('Sion · Día 3'), findsOneWidget);
    expect(drawings, [-1015]);
    await tester.tap(find.text('Sion'));
    await wait();
    expect(find.text('Visto en'), findsNothing); // not known: not told
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the map: a touch walks to the place under the finger', (tester) async {
    const channel = MethodChannel('test/map');
    final asked = <Object?>[];
    var trip = 0;
    Uint8List map(bool picture) {
      final b = Uint8List(40 + (picture ? 10 * 10 * 256 : 0));
      for (final (i, v) in [1, 10, 10, 1, 1, 0, 0, trip, 5, 5].indexed) {
        ByteData.sublistView(b).setInt32(i * 4, v, Endian.little);
      }
      return b;
    }

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'travel') asked.add(call.arguments);
      return call.method == 'map' ? map((call.arguments as Map)['version'] == 0) : null;
    });
    final journal = RudraJournal.parse('2\nw\t0\t\t\np\t5\t5\t0\tDanelf\n', const RudraJournal());
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: Center(child: SizedBox(width: 548, height: 560, child: RudraMap(channel: channel, journal: journal)))),
    ));
    for (var i = 0; i < 4 && find.byType(CustomPaint).evaluate().length < 2; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Sin visitar'), findsOneWidget);
    final picture = find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null && w.size.width == 500);
    // A little off its mark: to the place all the same.
    await tester.tapAt(tester.getCenter(picture) + const Offset(30, 24));
    expect(asked.single, {'area': false, 'x': 5, 'y': 5});
    trip = 1;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('De camino a Danelf…'), findsOneWidget);

    // Bigger, and moved by a finger: that is not a touch, and the touches go where they are seen.
    final at = tester.getCenter(picture);
    asked.clear();
    await tester.tap(find.byTooltip('Acercar'));
    await tester.tap(find.byTooltip('Acercar'));
    await tester.pump();
    await tester.dragFrom(at, const Offset(-400, -400));
    await tester.pump();
    expect(asked, isEmpty);
    await tester.tapAt(at);
    expect((asked.single as Map)['x'], greaterThan(5));
    await tester.tap(find.byTooltip('Volver a donde está el grupo'));
    await tester.pump();
    asked.clear();
    await tester.tapAt(at);
    expect((asked.single as Map)['x'], lessThan(5));
    // Never smaller than all of it.
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('Alejar'));
    }
    await tester.pump();
    asked.clear();
    await tester.tapAt(at + const Offset(30, 24));
    expect(asked.single, {'area': false, 'x': 5, 'y': 5});
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a mantra: its stars, its details, and out of the list only when sure', (tester) async {
    const channel = MethodChannel('test/erase');
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'moveMantra' || call.method == 'autoBattle') asked.add(call.arguments);
      return switch (call.method) {
        'moveMantra' => true,
        'battle' => 'c\t0\tSion\tCazador\t0\nm\t1\tIG\t1\t35\t2\t0\tDaño: Fuego.\t1\t0\t1\t3\nm\t3\tKI\t0\t10\t8\t0\t\t1024\t0\t0\t0\n',
        _ => null,
      };
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {'slot_flags.0': 128}, channel: channel)),
    ));
    Future<void> pass() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await pass();
    // The switch for the battles is there without one.
    await tester.tap(find.byType(Tab).at(3));
    await pass();
    await tester.tap(find.text('Combate automático'));
    expect(asked, [{'on': true}]);
    asked.clear();
    await tester.tap(find.byType(Tab).at(2));
    await pass();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.byIcon(Icons.star_half_rounded), findsOneWidget);
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(3));
    await tester.tap(find.text('KI'));
    await pass();
    expect(find.text('Este no va por fuerza: surte efecto o no.'), findsOneWidget);
    await tester.tap(find.text('Borrar'));
    await pass();
    expect(find.text('¿Borrar KI?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await pass();
    expect(asked, isEmpty);
    await tester.tap(find.text('KI'));
    await pass();
    await tester.tap(find.text('Borrar'));
    await pass();
    await tester.tap(find.text('Borrar'));
    await pass();
    expect(asked, [{'n': 2, 'how': 0}]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mantras of the other stories: asked once when one begins, and always at hand', (tester) async {
    const channel = MethodChannel('test/others');
    tester.view.physicalSize = const Size(2400, 3000);
    addTearDown(tester.view.reset);
    final asked = <Object?>[];
    var others = 'k\t17\t1\n';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'moveMantra') {
        asked.add(call.arguments);
        others = (call.arguments as Map)['how'] == 4 ? '' : 'k\t17\t0\n';
      }
      return switch (call.method) {
        'moveMantra' => true,
        'battle' => 'c\t0\tSion\tCazador\t0\n${others}m\t2\tIG\t1\t35\t2\t0\t\t1\t0\t1\t3\n',
        _ => null,
      };
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {'slot_flags.0': 128}, channel: channel)),
    ));
    Future<void> pass() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await pass();
    expect(find.text('Entre tú y yo'), findsOneWidget);
    await tester.tap(find.text('Empezar de cero'));
    await pass();
    expect(find.text('Entre tú y yo'), findsNothing);
    await tester.tap(find.byType(Tab).at(2));
    await pass();
    await tester.tap(find.text('Traer los de tus otras rutas (17)'));
    await pass();
    expect(find.textContaining('Traer los de'), findsNothing);
    // Another one begins.
    others = 'k\t5\t1\n';
    await pass();
    await tester.tap(find.text('Mantenerlos'));
    await pass();
    expect(find.text('Entre tú y yo'), findsNothing);
    expect(asked, [{'n': 0, 'how': 5}, {'n': 0, 'how': 4}, {'n': 0, 'how': 4}]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mantras: the reserve, and what is said of those heard and of what is added to them', (tester) async {
    const channel = MethodChannel('test/reserve');
    tester.view.physicalSize = const Size(2400, 6000);  // all the list at once
    addTearDown(tester.view.reset);
    final asked = <Object?>[];
    var on = 'l\n';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'moveMantra') asked.add(call.arguments);
      return switch (call.method) {
        'moveMantra' => true,
        'journal' => '2\nw\t0\t\t\nh\tIG\tYa escrito.\nh\tIGNA\tLo dice un libro.\nh\tLUS\nh\tNATES\t¡NATES!\nh\tTOU\n',
        'battle' => 'c\t0\tSion\tCazador\t0\n${on}z\t1\tKURI\t0\t0\t4\t1\t\t256\t0\t0\t0\nm\t2\tIG\t1\t35\t2\t0\t\t1\t0\t1\t3\n',
        _ => null,
      };
    });
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      home: Scaffold(body: RudraPanel(values: const {'slot_flags.0': 128}, channel: channel)),
    ));
    Future<void> pass() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> tap(String what) async {
      final it = what == 'IG' ? find.text(what).first : find.text(what).last;  // IG is in the guide of elements too
      await tester.ensureVisible(it);
      await tester.tap(it);
      await pass();
    }

    await pass();
    await tester.tap(find.byType(Tab).at(2));
    await pass();
    await tap('IG');
    await tap('A la reserva');
    await tap('KURI');
    await tap('Pasar a la lista');
    await tap('KURI');
    await tap('Borrar');
    await tap('Borrar');
    expect(asked, [{'n': 1, 'how': 1}, {'n': 0, 'how': 2}, {'n': 0, 'how': 3}]);
    // The maker is inside the page of the mantras.
    await tester.tap(find.text('Constructor de mantras'));
    await pass();
    expect(find.byType(RudraMaker), findsOneWidget);
    await tester.tap(find.text('Diccionario de mantras'));
    await pass();
    expect(find.byType(RudraMaker), findsNothing);
    expect(find.text('Prefijos y sufijos'), findsOneWidget);
    expect(find.text('TOU'), findsNWidgets(2));  // heard, and so in the guide too
    expect(find.text('???'), findsOneWidget);  // that of wind, still not known
    expect(find.text('IG'), findsNWidgets(2));  // written, and in the guide: not among the heard
    await tap('IGNA');
    expect(find.text('Lo dice un libro.'), findsOneWidget);
    await tap('Cerrar');
    await tap('NATES');
    expect(find.textContaining('Al final de un mantra de ataque'), findsOneWidget);
    expect(find.text('¡NATES!'), findsOneWidget);
    await tap('Cerrar');
    // Without the trick, those there can still come back, but no more go.
    on = '';
    await pass();
    await tap('IG');
    expect(find.text('A la reserva'), findsNothing);
    await tap('Cerrar');
    await tap('KURI');
    expect(find.text('Pasar a la lista'), findsOneWidget);
    await tap('Cerrar');
    expect(tester.takeException(), isNull);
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

  test('journal: places, dialogues and what is heard; the same version is the same one', () {
    const before = RudraJournal();
    const text = '3\nw\t1\tRuinas de Rulne\tPlanta 2\np\t41\t28\t1\tRuinas de Rulne\nd\t4\t5\t1\t\nd\t9\t9\t0\tBar\t0\n'
        't\tRuinas de Rulne\t\tHuey: ¡Sion!\x1fVen.\nt\t\t\tHora: las 3. Sí: ya\nh\tIGNA\nh\tLUS\tUna.\x1fFrase.\x1eOtra.\nzz\n';
    final j = RudraJournal.parse(text, before);
    expect((j.version, j.inside, j.place, j.entrances.single.name), (3, true, 'Ruinas de Rulne · Planta 2', 'Ruinas de Rulne'));
    expect([for (final d in j.doors) (d.outside, d.name)], [(true, ''), (false, 'Bar')]);
    expect(j.said.first.turns, [('Huey', '¡Sion!\nVen.')]);
    expect(const RudraSaid('', 'Se oye algo.\nRostam: ¿Qué...?\nHuey: ¡Sion! Mira: ahí.\nVen.\n¡Eh, oye: ven!').turns,
        [(null, 'Se oye algo.'), ('Rostam', '¿Qué...?'), ('Huey', '¡Sion! Mira: ahí.\nVen.\n¡Eh, oye: ven!')]);
    expect(j.heard, {'IGNA': isEmpty, 'LUS': ['Una.\nFrase.', 'Otra.']});
    expect(RudraJournal.parse('3\n', j), same(j));
    expect(RudraJournal.parse('', j), same(j));
    expect(RudraJournal.parse(null, j), same(j));
  });

  testWidgets('where was I: from the notebook, by touch', (tester) async {
    final j = RudraJournal.parse('4\nw\t0\t\t\na\tSion\t3\t90000\t2\nv\tVad\nv\tTorre Gigantes\nq\tSion\t¡Volvamos a la Torre!\nq\t\tEstá cerrado.\nu\tFoxy\t6\n', const RudraJournal());
    Future<void> open(RudraJournal journal) async {
      await tester.pumpWidget(GetMaterialApp(
        translations: AppTranslations(), locale: const Locale('es', 'ES'),
        home: Scaffold(body: SizedBox(width: 640, height: 360, child: RudraDialogues(journal: journal)))));
      await tester.tap(find.text('¿Por dónde iba?'));
      await tester.pumpAndSettle();
    }
    await open(j);
    for (final s in ['Historia de Sion · Días pasados: 3', 'Mapa del mundo', 'Vad → Torre Gigantes', 'Enemigos nuevos: 2 · Foxy, nivel 6']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.textContaining('Sion: ¡Volvamos', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    await open(const RudraJournal());
    expect(find.text('Aún no hay nada que recordar.'), findsOneWidget);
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

  testWidgets('the maker: pieces, the word they make, and which of the list could go', (tester) async {
    const channel = MethodChannel('test/maker');
    final asked = <Object?>[], gone = <String>[];
    var answer = 1;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.arguments);
      return answer;
    });
    List? kept = [['WI'], [], []];
    RudraOwnParts own() => RudraOwnParts(read: () async => kept, write: (all) async => kept = [for (final l in all) [...l]]);
    String word() => tester.widget<RudraLetters>(find.byType(RudraLetters).last).text.text;
    Future<void> show(String list) => tester.pumpWidget(GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('es', 'ES'),
          home: Scaffold(
            body: RudraMaker(
              channel: channel,
              mantras: RudraMantra.parse(list),
              parts: RudraParts(const ['LUS', 'IG'], const ['LEF']),
              own: own(),
              onErase: (m) => gone.add(m.name),
            ),
          ),
        ));
    Future<void> choose(int which, String what) async {
      await tester.tap(find.byType(DropdownButton<String>).at(which));
      await tester.pumpAndSettle();
      await tester.tap(find.text(what, findRichText: true).last);
      await tester.pumpAndSettle();
    }

    Future<void> write() async {
      await tester.ensureVisible(find.text('Crear mantra'));
      await tester.tap(find.text('Crear mantra'));
      await tester.pumpAndSettle();
    }

    // Number, name, element, power, cost, on everyone, what, tone, castable, at what, how strong.
    const old = 'm\t1\tIG\t1\t10\t2\t0\tDaño.\t1\t0\t1\t1\nm\t2\tIGREX\t1\t55\t5\t0\tDaño.\t1\t0\t1\t7\nm\t3\tIGNA\t1\t10\t2\t1\tDaño.\t1\t0\t1\t1\n';
    await show(old);
    await choose(1, 'IG (fuego)');
    await choose(2, 'LUS (fuerza +10)');
    expect(word(), 'IGLUS');
    await write();
    expect(asked, [{'word': 'IGLUS'}]);
    await show('${old}m\t4\tIGLUS\t1\t20\t2\t0\tDaño.\t1\t0\t1\t3\n');
    expect(find.text('IGLUS escrito.'), findsOneWidget);
    // Side by side with the most alike; the others can be chosen.
    expect(find.byType(RudraVersus), findsOneWidget);
    expect(tester.widget<RudraVersus>(find.byType(RudraVersus)).b.name, 'IG');
    await tester.tap(find.widgetWithText(ChoiceChip, 'IGREX'));
    await tester.pumpAndSettle();
    expect(tester.widget<RudraVersus>(find.byType(RudraVersus)).b.name, 'IGREX');
    expect(find.text('55'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'IG'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Borrar').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Borrar'));
    await tester.pumpAndSettle();
    expect(gone, ['IG']);

    // LUS after LEF, that the game made of fire: it says so, and only those of fire are there to compare.
    await show('m\t1\tLEF\t0\t20\t2\t0\tRecupera PV.\t64\t1\t2\t3\nm\t2\tIG\t1\t10\t1\t0\tDaño.\t1\t0\t1\t1\nm\t3\tLEFLUS\t1\t20\t2\t0\tDaño.\t1\t0\t1\t2\n');
    await choose(1, 'LEF (cura)');
    await write();
    expect(find.textContaining('LEF es de cura, pero LEFLUS es de fuego'), findsOneWidget);
    expect(tester.widget<RudraVersus>(find.byType(RudraVersus)).b.name, 'IG');
    // Another that heals is not compared with one that brings back to life.
    await show('m\t1\tANIMUS\t0\t40\t8\t0\tResurrección.\t64\t1\t2\t7\nm\t3\tLEFLUS\t0\t40\t4\t0\tRecupera PV.\t64\t1\t2\t7\n');
    expect(find.byType(RudraVersus), findsNothing);
    await show(old);
    await choose(1, 'IG (fuego)');

    // What is not in the list, written by the player.
    await choose(0, 'Escribe el tuyo…');
    await tester.enterText(find.byType(TextField).first, 'wa r2');
    await tester.pumpAndSettle();
    expect(word(), 'WARIGLUS');
    await tester.enterText(find.byType(TextField).first, 'WARWARWAR');
    await tester.pumpAndSettle();
    expect(find.text('Un mantra tiene 12 letras como mucho.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'WAR');
    await tester.pumpAndSettle();
    // Accepting it keeps it, and waits for the rest.
    final before = asked.length;
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(asked.length, before);
    expect(kept, [['WI', 'WAR'], [], []]);
    expect(word(), 'WARIGLUS');
    expect(find.text('Quitar WAR de los guardados'), findsOneWidget);
    answer = 3;
    await write();
    expect(asked.last, {'word': 'WARIGLUS'});
    expect(find.textContaining('No te quedan huecos'), findsOneWidget);
    expect(find.textContaining('Estos son los que menos falta hacen'), findsOneWidget);
    // There for another game, until it is taken out.
    await tester.pumpWidget(const SizedBox());
    await show(old);
    await tester.pumpAndSettle();
    await choose(0, 'WAR (fuerza +16)');
    await tester.tap(find.text('Quitar WAR de los guardados'));
    await tester.pumpAndSettle();
    expect(kept, [['WI'], [], []]);
    expect(word(), '');
    // One that this game knows is kept too, for those that do not.
    await choose(2, 'Escribe el tuyo…');
    await tester.enterText(find.byType(TextField).first, 'LUS');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(kept, [['WI'], [], ['LUS']]);
    await tester.tap(find.text('Quitar LUS de los guardados'));
    await tester.pumpAndSettle();
    expect(word(), 'LUS');  // still known
    // Written whole.
    answer = 1;
    await choose(1, 'IG (fuego)');
    await tester.enterText(find.byType(TextField), 'aquna');
    await tester.pumpAndSettle();
    await write();
    expect(asked.last, {'word': 'AQUNA'});
    await tester.pumpWidget(const SizedBox());
  });

  test('pieces of mantras: only from what has been seen', () {
    expect(RudraParts(const [], const []).roots, isEmpty);
    expect(RudraParts(const ['IGNATES'], const []).suffixes, ['NATES']);
    expect(RudraParts(const ['ES?IRI'], const []).prefixes, ['ES']);
    expect(RudraParts(const ['ES?IRI'], const []).suffixes, ['IRI']);
    // What has been heard in one real game, and the mantras written in it.
    final p = RudraParts(const [
      'LUS', 'TOME', 'PHEMEL', 'SERE', 'SOA', 'TRICK', 'CORBO?IS', 'P?TEIE', 'KO?TOW', '?HEMEL', 'LEF', 'TOU', 'IG', 'TEO',
      'AQU', 'QUAL', 'RAH', 'AQUNA', 'YOUTEONA', 'IGNATES', 'BRA?AM', 'AIRFLOW', 'IGRANDE', 'WORALLEY',
    ], const ['ESIRI', 'LEFLUSMA', 'LEFLUS', 'ANIMUS', 'KOIGTOW', 'IGNILUS', 'ESIRIM', 'WORALL']);
    expect(p.roots, ['IG', 'AQU', 'TOU', 'TEO', 'SOA', 'SERE', 'LEF']);  // no whole mantras
    expect(p.prefixes, ['BRA', 'QUAL', 'RAH', 'YOU', 'KO']);
    expect(p.suffixes, ['LUS', 'TOME', 'NA', 'RANDE', 'NATES', 'HEMEL', 'MA', 'TOW']);
    expect(rudraRealPrefixes, containsAll(['ES', 'YOU', 'LUC', 'WAR', 'GRAN', 'LAR']));
    expect(rudraRealSuffixes, containsAll(rudraAffixes.keys));
    // With nothing but the mantras written, what they are made of.
    final own = RudraParts(const [], const ['LEFLUSMA', 'KOIGTOW', 'SERENAMEL', 'GRANTEONA', 'AQUXYZ']);
    expect(own.prefixes, ['KO', 'GRAN']);
    expect(own.roots, ['IG', 'AQU', 'TEO', 'SERE', 'LEF']);
    expect(own.suffixes, ['LUS', 'NA', 'MEL', 'MA', 'TOW']);
  });

  testWidgets('with kana a mantra is written whole, and the answer is told', (tester) async {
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
      home: const Scaffold(body: RudraWriter(channel: channel)),
    ));
    await tester.enterText(find.byType(TextField), 'アカ');
    await tester.tap(find.text('Escribir'));
    await tester.pumpAndSettle();
    expect(asked, [{'word': 'アカ'}]);
    expect(find.text('アカ escrito.'), findsOneWidget);
    answer = 2;
    await tester.enterText(find.byType(TextField), 'アカ');
    await tester.tap(find.text('Escribir'));
    await tester.pumpAndSettle();
    expect(find.text('Ya tienes アカ.'), findsOneWidget);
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

  test('everyone of the story is told of, in every language', () {
    for (final MapEntry(key: language, value: texts) in AppTranslations().keys.entries) {
      for (var who = 0; who < 50; ++who) {
        expect(texts['rudra_who_$who'], isNotEmpty, reason: '$language $who');
      }
      expect(texts['rudra_who_50'], isNull);
    }
  });
}
