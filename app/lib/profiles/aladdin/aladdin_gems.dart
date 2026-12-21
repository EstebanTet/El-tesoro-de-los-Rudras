/// Red gems of Aladdin: which bit of the chapter's mask ($0373-$0374) each
/// one sets, stage by stage.
///
/// The bits come from the game's own code and data (USA ROM, crc32 124d8e4d):
/// - picking one up (83:BC53) adds 1 to $0375 and sets in $0373 the word at
///   80:D1B6 + (parameter & 0Fh); a gem whose bit is set is not red again
///   (83:BC23), also after losing a life;
/// - the objects of a stage are 6-byte records (type, parameter, x, y) from
///   82:8A7A; a red gem is type 35h with bit 10h in its parameter.
/// Every chapter has ten, 70 in the game: the number the ending compares
/// $0376 with (82:B212).
library;

/// [chapter][stage]: the gems' bits, in the order the player meets them from
/// left to right.
const aladdinRedGems = <List<List<int>>>[
  [
    [0x0001, 0x0200, 0x0002, 0x0400],
    [0x0004, 0x0800],
    [0x0008, 0x0010, 0x2000, 0x1000],
    [],
  ],
  [
    [0x0001, 0x0010, 0x0200, 0x0002, 0x0400, 0x2000],
    [0x0004, 0x0800, 0x0008, 0x1000],
  ],
  [
    [0x0001, 0x0200, 0x0002, 0x0400, 0x0004, 0x0800, 0x0008, 0x1000, 0x0010, 0x2000],
    [],
  ],
  [
    [0x0008, 0x1000, 0x0010],
    [0x0200, 0x0002, 0x0400, 0x0004],
    [0x0800, 0x0001, 0x2000],
  ],
  [
    [0x0001, 0x0200, 0x0002, 0x0400, 0x0004],
    [0x0800, 0x0008, 0x1000, 0x0010],
    [0x2000],
  ],
  [
    [0x0001, 0x0004, 0x0200, 0x0002, 0x0400],
    [0x0800, 0x0008, 0x1000],
    [0x0010, 0x2000],
    [],
  ],
  [
    [0x0001, 0x0200, 0x0002, 0x0400, 0x0004, 0x0800, 0x0008, 0x1000, 0x0010, 0x2000],
  ],
];

/// Whether each red gem of the stage was taken, left to right; null while the
/// place or the mask is unknown.
List<bool>? aladdinStageGems(int? chapter, int? stage, int? mask) {
  if (chapter == null || stage == null || mask == null) return null;
  if (chapter >= aladdinRedGems.length) return null;
  final stages = aladdinRedGems[chapter];
  if (stage >= stages.length) return null;
  return [for (final bit in stages[stage]) mask & bit != 0];
}

/// Red gems taken and in total in the whole chapter; null when unknown.
(int, int)? aladdinChapterGems(int? chapter, int? mask) {
  if (chapter == null || mask == null || chapter >= aladdinRedGems.length) return null;
  final bits = aladdinRedGems[chapter].expand((s) => s);
  return (bits.where((b) => mask & b != 0).length, bits.length);
}
