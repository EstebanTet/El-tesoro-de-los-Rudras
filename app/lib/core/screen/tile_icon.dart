/// A small picture a profile draws from the game's own background tiles in
/// video RAM (in-app emulator only), such as Super Metroid's HUD item icons.
/// Nothing is stored: the tiles and palette are read from the running game.
///
/// [entries] are tilemap words as the game writes them (tile number bits
/// 0-9, palette bits 10-12, h flip bit 14, v flip bit 15), [cols] per row.
/// With [highlight] a second picture is drawn with that palette (e.g. the
/// selected HUD item). [whenWatch] / [whenValues] limit reading to moments
/// when the game has those tiles loaded (e.g. gameplay, not the pause screen).
class TileIcon {
  const TileIcon({
    required this.id,
    required this.bg,
    required this.bpp,
    required this.cols,
    required this.entries,
    this.highlight,
    this.whenWatch,
    this.whenValues = const [],
    this.source,
  });

  final String id;
  final int bg;
  final int bpp;
  final int cols;
  final List<int> entries;
  final int? highlight;
  final String? whenWatch;
  final List<int> whenValues;
  final String? source;

  int get rows => entries.length ~/ cols;
  int get width => cols * 8;
  int get height => rows * 8;

  /// Whether to read now, given the profile's current values.
  bool active(Map<String, int?> values) {
    if (whenWatch == null) return true;
    final v = values[whenWatch];
    return v != null && whenValues.contains(v);
  }

  /// [entries] with their palette bits set to [highlight].
  List<int> get highlighted => [
    for (final e in entries) (e & ~0x1C00) | ((highlight ?? 0) & 7) << 10,
  ];

  static int? _hex(Object? v) => v == null
      ? null
      : int.tryParse(
          v.toString().replaceFirst(RegExp(r'^(0x|\$)'), ''),
          radix: 16,
        );

  factory TileIcon.fromJson(String id, Map<String, dynamic> j) {
    final when = j['when'] is Map
        ? (j['when'] as Map).cast<String, dynamic>()
        : null;
    return TileIcon(
      id: id,
      bg: (j['bg'] as num).toInt(),
      bpp: (j['bpp'] as num).toInt(),
      cols: (j['cols'] as num).toInt(),
      entries: [for (final e in j['tiles'] as List) _hex(e)!],
      highlight: (j['highlight'] as num?)?.toInt(),
      whenWatch: when?['watch'] as String?,
      whenValues: [
        for (final v in (when?['values'] as List?) ?? const [])
          if (_hex(v) case final int n) n,
      ],
      source: j['source'] as String?,
    );
  }
}
