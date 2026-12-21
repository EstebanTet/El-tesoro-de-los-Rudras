import 'package:dsnes/bottom/bottom_window_focus.dart';
import 'package:dsnes/settings/ra_emulator_login_controller.dart';
import 'package:dsnes/i18n/app_translations.dart';
import 'package:dsnes/settings/ra_emulator_login_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const bottom = MethodChannel('com.sebappz.dsnes/bottom');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(bottom, (call) async {
      calls.add('${call.method}:${call.arguments}');
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.textInput, (call) async {
      calls.add('textInput:${call.method}');
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(bottom, null);
    messenger.setMockMethodCallHandler(SystemChannels.textInput, null);
  });

  test('making the window focusable asks for the keyboard again', () async {
    await const BottomWindowFocus().set(focusable: true);
    expect(calls, ['setFocusable:true', 'textInput:TextInput.show']);
  });

  test('making it unfocusable does not ask for the keyboard', () async {
    await const BottomWindowFocus().set(focusable: false);
    expect(calls, ['setFocusable:false']);
  });

  test('a missing channel is ignored', () async {
    messenger.setMockMethodCallHandler(bottom, null);
    await const BottomWindowFocus().set(focusable: true);
  });

  testWidgets('the login form takes the window focus only while a field has focus',
      (tester) async {
    final c = RaEmulatorLoginController(windowFocus: const BottomWindowFocus());
    addTearDown(c.dispose);
    await tester.pumpWidget(GetMaterialApp(
      translations: AppTranslations(),
      locale: const Locale('en', 'US'),
      home: Scaffold(body: SingleChildScrollView(child: RaEmulatorLoginCard(login: c))),
    ));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    expect(calls, contains('setFocusable:true'));
    calls.clear();
    c.userFocus.unfocus();
    await tester.pump();
    expect(calls, ['setFocusable:false']);
  });
}
