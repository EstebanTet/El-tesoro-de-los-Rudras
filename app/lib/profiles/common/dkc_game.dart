/// What the KONG tracker and the panel need to know about one Donkey Kong
/// Country game, decoded from its profile's values.
abstract class DkcGame {
  const DkcGame();

  /// True in a level (bonus rooms included), false on the map, null when it
  /// cannot be told (screen transitions): keep the previous answer.
  bool? inLevel(Map<String, int?> values);

  /// Id of the level being played (as in the game's level table), or null.
  int? level(Map<String, int?> values);

  /// KONG letters of the current level as 4 bits: K 0x1, O 0x2, N 0x4, G 0x8.
  int? kong(Map<String, int?> values);
}

/// Turns a game's KONG byte into K/O/N/G bits (see [DkcGame.kong]).
int? dkcKongBits(int? raw, {List<int> masks = const [0x01, 0x02, 0x04, 0x08], int? allMask}) {
  if (raw == null) return null;
  if (allMask != null && raw & allMask != 0) return 0x0F;
  var out = 0;
  for (var i = 0; i < 4; i++) {
    if (raw & masks[i] != 0) out |= 1 << i;
  }
  return out;
}

/// Number of letters in K/O/N/G bits.
int dkcKongCount(int bits) =>
    (bits & 1) + (bits >> 1 & 1) + (bits >> 2 & 1) + (bits >> 3 & 1);
