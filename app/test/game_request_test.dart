import 'package:dsnes/settings/game_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prefills title and game field', () {
    final u = GameRequest.issueUrl(' Chrono Trigger (USA) ');
    expect(u.toString(), startsWith('https://github.com/zhelon/DSnes/issues/new?'));
    expect(u.queryParameters['template'], 'game_request.yml');
    expect(u.queryParameters['title'], '[Game request] Chrono Trigger (USA)');
    expect(u.queryParameters['game'], 'Chrono Trigger (USA)');
  });

  test('empty name leaves the field for GitHub', () {
    final u = GameRequest.issueUrl('');
    expect(u.queryParameters.containsKey('game'), isFalse);
  });

  test('encodes special characters', () {
    final u = GameRequest.issueUrl('Tom & Jerry #2');
    expect(u.toString(), isNot(contains('& J')));
    expect(u.queryParameters['game'], 'Tom & Jerry #2');
  });
}
