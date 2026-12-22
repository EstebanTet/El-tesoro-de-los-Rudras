import 'package:dsnes/core/display_bridge.dart';
import 'package:dsnes/core/settings_service.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/i18n/en_us.dart';
import 'package:dsnes/i18n/es_es.dart';
import 'package:dsnes/library/game_entry.dart';
import 'package:dsnes/library/home_page.dart';
import 'package:dsnes/library/library_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'support/test_storage_folder.dart';

const other = {'name': 'Another game.sfc', 'ext': 'sfc', 'uri': 'content://o', 'size': 1, 'isGame': false};
const mine = {'name': 'Mi ROM.sfc', 'ext': 'sfc', 'uri': 'content://m', 'size': 1, 'isGame': true};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const library = MethodChannel('com.sebappz.dsnes/library');

  test('the game is always the same one, whatever else is in the folder', () {
    GameEntry rom(String name, bool isGame) => GameEntry.fromMap({...mine, 'name': name, 'isGame': isGame});
    expect(LibraryController.pick([]), isNull);
    expect(LibraryController.pick([rom('a.sfc', false)]), isNull);
    expect(LibraryController.pick([rom('c.sfc', true), rom('a.sfc', false), rom('b.sfc', true)])?.fileName, 'b.sfc');
  });

  /// Opens the first page; returns the ROMs it starts. [scan] is what the folder has.
  Future<List<String>> open(WidgetTester tester, {bool folder = true, List<Map>? scan, String? leftFor}) async {
    final played = <String>[];
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), TestStorageFolder.handler());
    messenger.setMockMethodCallHandler(library, (call) async {
      switch (call.method) {
        case 'scanFolder':
          if (scan == null) throw PlatformException(code: 'library_error');
          return scan;
        case 'pickFolder':
          return {'uri': 'content://picked', 'label': 'SNES'};
        case 'takeLeftFor':
          return leftFor;
        case 'playInternal':
          played.add((call.arguments as Map)['uri'] as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(library, null));
    addTearDown(Get.reset);
    await tester.runAsync(GetStorage.init);
    Get.put(DisplayBridge());
    final settings = Get.put(SettingsService());
    if (folder) settings.config.value = settings.config.value.withRomFolder(uri: 'content://f', label: 'f');
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('es', 'ES'),
      initialRoute: '/',
      getPages: [
        GetPage(name: '/', page: () => const HomePage(), binding: BindingsBuilder.put(LibraryController.new)),
        GetPage(name: '/settings', page: () => const Scaffold(body: Text('ajustes'))),
      ],
    ));
    await tester.pumpAndSettle();
    return played;
  }

  testWidgets('the first time it asks for the folder, and starts the game found in it', (tester) async {
    final played = await open(tester, folder: false, scan: [other, mine]);
    expect(find.text('home_welcome'.tr), findsOneWidget);
    expect(played, isEmpty);
    await tester.tap(find.text('choose_folder'.tr));
    // The choice is written to a real file, in several steps.
    for (var i = 0; i < 20 && played.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(played, ['content://m']);
  });

  testWidgets('says so when the folder has other games only', (tester) async {
    expect(await open(tester, scan: [other]), isEmpty);
    expect(find.text('home_not_found'.tr), findsOneWidget);
    expect(find.text('rescan'.tr), findsOneWidget);
  });

  testWidgets('says so when the folder can no longer be read', (tester) async {
    expect(await open(tester), isEmpty);
    expect(find.text('library_scan_failed'.tr), findsOneWidget);
  });

  testWidgets('the first page asks for the language, and the menus follow it', (tester) async {
    await open(tester, folder: false);
    expect(find.text('日本語'), findsOneWidget);
    for (final (name, texts) in [('Español', esES), ('English', enUS)]) {
      await tester.tap(find.text(name));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.text(texts['settings']!), findsOneWidget);
    }
  });

  testWidgets('leaving the game shows the first page and does not start it again', (tester) async {
    final played = await open(tester, scan: [mine], leftFor: 'library');
    expect(played, isEmpty);
    await tester.tap(find.text('emu_start_play'.tr));
    await tester.pumpAndSettle();
    expect(played, ['content://m']);
  });

  testWidgets('leaving the game for Settings goes back to the game afterwards', (tester) async {
    final played = await open(tester, scan: [mine], leftFor: 'settings');
    expect(find.text('ajustes'), findsOneWidget);
    expect(played, isEmpty);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(played, ['content://m']);
  });
}
