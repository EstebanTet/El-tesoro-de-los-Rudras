import 'package:dsnes/profiles/game_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Addresses with no public source, measured with the game running (docs/NOTAS.md).
const _measuredOnly = {'slot_flags', 'level', 'attack', 'defence', 'magic_defence'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every address says where it comes from', () async {
    final profile = await GameProfile.load();
    expect(profile.watches, isNotEmpty);
    for (final w in profile.watches) {
      expect(w.isConfirmed, isTrue, reason: w.id);
      expect(w.source, _measuredOnly.contains(w.id) ? isNotNull : contains('https://'), reason: w.id);
    }
  });
}
