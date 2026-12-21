import 'package:dsnes/bottom/panel_idle_watch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 11, 20);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  test('never fires before a game has run', () {
    final r = PanelIdleRule();
    expect(r.update(hasGame: false, now: at(0)), isFalse);
    expect(r.update(hasGame: false, now: at(600)), isFalse);
  });

  test('fires once after a minute without the game', () {
    final r = PanelIdleRule();
    expect(r.update(hasGame: true, now: at(0)), isFalse);
    expect(r.update(hasGame: false, now: at(10)), isFalse);
    expect(r.update(hasGame: false, now: at(65)), isFalse);
    expect(r.update(hasGame: false, now: at(70)), isTrue);
    expect(r.update(hasGame: false, now: at(200)), isFalse);
  });

  test('a game coming back resets the wait', () {
    final r = PanelIdleRule();
    r.update(hasGame: true, now: at(0));
    r.update(hasGame: false, now: at(10));
    r.update(hasGame: true, now: at(50)); // next game picked in the menu
    expect(r.update(hasGame: false, now: at(60)), isFalse);
    expect(r.update(hasGame: false, now: at(100)), isFalse);
    expect(r.update(hasGame: false, now: at(120)), isTrue);
  });
}
