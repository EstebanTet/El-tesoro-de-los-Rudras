import 'dart:typed_data';

import '../core/memory/block_planner.dart';
import '../core/memory/memory_source.dart';
import '../core/screen/screen_region.dart';
import '../core/screen/tile_icon.dart';

/// How a watched value is turned from raw bytes into an int.
enum Decoder {
  /// Unsigned byte.
  u8,

  /// Unsigned 16-bit little-endian (SNES native order).
  u16le,

  /// Unsigned 24-bit little-endian (long pointers).
  u24le,

  /// 0 or 1: any non-zero byte is 1.
  boolean,

  /// Packed BCD (0x42 -> 42), little-endian over [WatchedAddress.size] bytes.
  bcd,
}

/// One value a profile reads from RAM.
///
/// [address] is null while it has not been confirmed: the engine skips it and
/// the widget shows a placeholder. [source] records where an address comes
/// from (RetroAchievements code notes, Data Crystal, TCRF, own RAM search).
///
/// With [count] > 1 it is an array (e.g. 22 player X positions): element i
/// is at `address + i * stride` and is published as value `"<id>.<i>"`.
class WatchedAddress {
  const WatchedAddress({
    required this.id,
    required this.address,
    this.size = 1,
    this.decoder = Decoder.u8,
    this.mask,
    this.count = 1,
    int? stride,
    this.todo,
    this.source,
  }) : stride = stride ?? size;

  final String id;
  final int? address;
  final int size;
  final Decoder decoder;

  /// Optional bit mask applied after decoding.
  final int? mask;

  /// Number of elements (1 = a single value).
  final int count;

  /// Bytes between elements; defaults to [size].
  final int stride;
  final String? todo;
  final String? source;

  bool get isConfirmed => address != null;

  bool get isArray => count > 1;

  /// Bytes covered by every element.
  int get span => stride * (count - 1) + size;

  /// Value keys this watch publishes.
  List<String> get keys =>
      isArray ? [for (var i = 0; i < count; i++) elementKey(id, i)] : [id];

  static String elementKey(String id, int i) => '$id.$i';

  int decode(Uint8List b) {
    var v = switch (decoder) {
      Decoder.u8 => b[0],
      Decoder.u16le => b[0] | (b[1] << 8),
      Decoder.u24le => b[0] | (b[1] << 8) | (b[2] << 16),
      Decoder.boolean => b.take(size).any((x) => x != 0) ? 1 : 0,
      Decoder.bcd => _bcd(b),
    };
    if (mask != null) v &= mask!;
    return v;
  }

  int _bcd(Uint8List b) {
    var v = 0;
    var mul = 1;
    for (var i = 0; i < size; i++) {
      v += ((b[i] & 0x0f) + ((b[i] >> 4) & 0x0f) * 10) * mul;
      mul *= 100;
    }
    return v;
  }

  factory WatchedAddress.fromJson(Map<String, dynamic> j) {
    final decoder = Decoder.values.firstWhere(
      (d) => d.name == j['decoder'],
      orElse: () => Decoder.u8,
    );
    final defaultSize = switch (decoder) {
      Decoder.u16le => 2,
      Decoder.u24le => 3,
      _ => 1,
    };
    return WatchedAddress(
      id: j['id'] as String,
      address: _parseInt(j['address']),
      size: (j['size'] as num?)?.toInt() ?? defaultSize,
      decoder: decoder,
      mask: _parseInt(j['mask']),
      count: (j['count'] as num?)?.toInt() ?? 1,
      stride: (j['stride'] as num?)?.toInt(),
      todo: j['todo'] as String?,
      source: j['source'] as String?,
    );
  }
}

/// How a profile recognises its game from `GET_STATUS`.
///
/// crc32 is the strongest match but only RetroArch stable reports it (and it
/// changes with headered dumps); the file name is the fallback.
class ProfileDetection {
  const ProfileDetection({
    this.systems = const [],
    this.crc32 = const [],
    this.nameContains = const [],
    this.nameExcludes = const [],
  });

  final List<String> systems;
  final List<int> crc32;
  final List<String> nameContains;
  final List<String> nameExcludes;

  bool matches(CoreStatus s) {
    if (!s.hasContent) return false;
    if (systems.isNotEmpty && s.system != null && !systems.contains(s.system)) {
      return false;
    }
    if (s.crc32 != null && crc32.contains(s.crc32)) return true;
    final name = s.gameName?.toLowerCase();
    if (name == null) return false;
    if (nameExcludes.any((x) => name.contains(x.toLowerCase()))) return false;
    return nameContains.any((x) => name.contains(x.toLowerCase()));
  }

  factory ProfileDetection.fromJson(Map<String, dynamic> j) => ProfileDetection(
    systems: _strings(j['systems']),
    crc32: _strings(
      j['crc32'],
    ).map((s) => int.tryParse(s, radix: 16)).whereType<int>().toList(),
    nameContains: _strings(j['nameContains']),
    nameExcludes: _strings(j['nameExcludes']),
  );
}

/// Data half of a game profile (loaded from `assets/profiles/<id>.json`).
/// Top-screen crop for the advanced view, and the game's HUD hidden in it
/// (see android/app/src/main/cpp/top_clean.cpp). Lines are base lines of 224.
class TopCrop {
  const TopCrop({
    required this.y,
    required this.h,
    this.hideBg = 0,
    this.hideBgModes = 1,
    this.cleanLines = 0,
    this.objPalette = -1,
    this.objNameselect = 0,
    this.objTiles = const [],
    this.keepColorMath = true,
    this.colorMathOffModes = 0,
    this.scene,
    this.fill = false,
  });

  final int y;
  final int h;

  /// Background layer (1-4) hidden; 0 for none.
  final int hideBg;

  /// BG modes [hideBg] applies on, bit n = mode n (mode 0 by default).
  final int hideBgModes;

  /// Last line redrawn without the HUD (base lines, 1-based); 0 = every
  /// shown line. For a HUD strip over the picture (Super Castlevania IV).
  final int cleanLines;

  /// Sprites with this palette and name table are hidden; -1 for none.
  final int objPalette;
  final int objNameselect;

  /// Sprite tiles hidden (nameselect * 100h + character), for HUD sprites
  /// that share their palette with the game's (ISS Deluxe's radar dots).
  final List<int> objTiles;

  /// False turns color math off on mode 7 lines.
  final bool keepColorMath;

  /// BG modes whose lines get color math turned off, bit n = mode n (ISS
  /// Deluxe tints its radar box with it).
  final int colorMathOffModes;

  /// Every mode color math is turned off on, for the native side.
  int get mathOffModes => colorMathOffModes | (keepColorMath ? 0 : 0x80);

  /// When the crop applies, if not the whole time the profile's scene is in a
  /// level (e.g. Super Metroid's pause screen is in a level but full screen).
  final SceneRule? scene;

  /// The cropped strip fills the top screen's height (SMK's short race view).
  /// Otherwise it keeps the whole picture's scale, centered.
  final bool fill;

  bool get cleans => hideBg != 0 || objPalette >= 0 || objTiles.isNotEmpty || mathOffModes != 0;

  factory TopCrop.fromJson(Map<String, dynamic> j) {
    final hide = (j['hide'] as Map?)?.cast<String, dynamic>() ?? const {};
    return TopCrop(
      y: (j['y'] as num).toInt(),
      h: (j['h'] as num).toInt(),
      // "bgMode0": n hides BGn on mode 0 lines (SMK); "bg" with "bgModes"
      // hides it on lines of those modes.
      hideBg: (hide['bg'] as num?)?.toInt() ?? (hide['bgMode0'] as num?)?.toInt() ?? 0,
      hideBgModes: hide['bgModes'] is List
          ? (hide['bgModes'] as List).fold<int>(0, (m, e) => m | 1 << (e as num).toInt())
          : 1,
      cleanLines: (hide['lines'] as num?)?.toInt() ?? 0,
      objPalette: (hide['objPalette'] as num?)?.toInt() ?? -1,
      objNameselect: (hide['objNameselect'] as num?)?.toInt() ?? 0,
      objTiles: [
        for (final t in (hide['objTiles'] as List?) ?? const [])
          if (_parseInt(t) case final int n) n,
      ],
      keepColorMath: hide['colorMathMode7'] != true,
      colorMathOffModes: hide['colorMathOff'] is List
          ? (hide['colorMathOff'] as List).fold<int>(0, (m, e) => m | 1 << (e as num).toInt())
          : 0,
      fill: j['fill'] == true,
      scene: j['scene'] is Map
          ? SceneRule.fromJson((j['scene'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}

/// The widget half lives in `lib/profiles/<id>/` and is looked up by [id].
class GameProfile {
  const GameProfile({
    required this.id,
    required this.title,
    required this.detection,
    required this.watches,
    this.constants = const {},
    this.scene,
    this.screen = const {},
    this.tiles = const {},
    this.topCrop,
  });

  final String id;

  /// Base lines (of 224) to show on the top screen while in a level, for a
  /// split-screen game whose other half DSnes replaces on the bottom screen
  /// (in-app emulator only). Null: the whole picture.
  final TopCrop? topCrop;

  /// Parts of the game picture shown on the bottom screen (in-app emulator
  /// only), by id.
  final Map<String, ScreenRegion> screen;

  /// Icons drawn from the game's background tiles (in-app emulator only), by
  /// id.
  final Map<String, TileIcon> tiles;

  /// Tells a level apart from menus and maps; null when the profile has no
  /// such rule.
  final SceneRule? scene;

  /// True inside a level, false in a menu or map, null when unknown (no rule,
  /// or its address is not confirmed or not read yet).
  bool? inLevel(Map<String, int?> values) => scene?.inLevel(values);

  /// Game title as in the original; not translated.
  final String title;
  final ProfileDetection detection;
  final List<WatchedAddress> watches;

  /// Fixed numbers the widget needs that are not read from RAM (e.g. pitch
  /// bounds in game units). Same rules as addresses: "TODO" (null) until
  /// there is a source.
  final Map<String, int?> constants;

  /// Every value key, all null (unknown).
  Map<String, int?> get emptyValues => {
    for (final w in watches)
      for (final k in w.keys) k: null,
  };

  Iterable<WatchedAddress> get confirmed => watches.where((w) => w.isConfirmed);

  /// Reads planned for one poll: confirmed addresses merged into blocks.
  List<MemoryBlock> get blocks =>
      BlockPlanner.plan(confirmed.map((w) => (w.address!, w.span)));

  /// Slices the block reads into decoded values (null = unknown).
  Map<String, int?> decodeAll(Map<MemoryBlock, Uint8List?> reads) {
    final out = emptyValues;
    for (final w in confirmed) {
      for (final entry in reads.entries) {
        final block = entry.key;
        final data = entry.value;
        if (data == null) continue;
        final off = w.address! - block.start;
        if (off < 0 || off + w.span > data.length) continue;
        for (var i = 0; i < w.count; i++) {
          final o = off + i * w.stride;
          out[w.isArray ? WatchedAddress.elementKey(w.id, i) : w.id] = w.decode(
            Uint8List.sublistView(data, o, o + w.size),
          );
        }
        break;
      }
    }
    return out;
  }

  factory GameProfile.fromJson(Map<String, dynamic> j) => GameProfile(
    id: j['id'] as String,
    title: j['title'] as String,
    detection: ProfileDetection.fromJson(
      (j['detect'] as Map?)?.cast<String, dynamic>() ?? const {},
    ),
    watches: ((j['watch'] as List?) ?? const [])
        .map((e) => WatchedAddress.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
    constants: {
      for (final e in ((j['constants'] as Map?) ?? const {}).entries)
        if (!e.key.toString().startsWith('_'))
          e.key.toString(): _parseInt(
            e.value is Map ? (e.value as Map)['value'] : e.value,
          ),
    },
    scene: j['scene'] is Map
        ? SceneRule.fromJson((j['scene'] as Map).cast<String, dynamic>())
        : null,
    topCrop: j['topCrop'] is Map
        ? TopCrop.fromJson((j['topCrop'] as Map).cast<String, dynamic>())
        : null,
    screen: {
      for (final e in ((j['screen'] as Map?) ?? const {}).entries)
        if (!e.key.toString().startsWith('_') && e.value is Map)
          e.key.toString(): ScreenRegion.fromJson(
            e.key.toString(),
            (e.value as Map).cast<String, dynamic>(),
          ),
    },
    tiles: {
      for (final e in ((j['tiles'] as Map?) ?? const {}).entries)
        if (!e.key.toString().startsWith('_') && e.value is Map)
          e.key.toString(): TileIcon.fromJson(
            e.key.toString(),
            (e.value as Map).cast<String, dynamic>(),
          ),
    },
  );
}

/// "In a level" test on one watched value: the value is in [levelValues], or
/// (when only [menuValues] is given) not in [menuValues]. Values are hex like
/// addresses.
///
/// Or a plausibility check, for games whose WRAM holds junk before a save is
/// loaded: the value is at most [max] (hex, like the values) and/or at most
/// the value of the watch [atMost] (e.g. FP never above max FP).
///
/// [all] adds more rules that must hold too: false if any is false, else
/// null if any is unknown.

class SceneRule {
  const SceneRule({
    this.watch,
    this.levelValues = const [],
    this.menuValues = const [],
    this.all = const [],
    this.max,
    this.atMost,
    this.holdMs = 0,
  });

  final String? watch;

  /// How long (ms) the panel stays after the rule stops holding, for games
  /// whose flag drops for a moment inside a level (Aladdin while a lost life
  /// restarts). 0: it goes at once. Top-level rule only.
  final int holdMs;
  final List<int> levelValues;
  final List<int> menuValues;
  final List<SceneRule> all;
  final int? max;
  final String? atMost;

  bool? inLevel(Map<String, int?> values) {
    if (watch == null && all.isEmpty) return null;
    final results = [
      if (watch != null) _own(values),
      for (final r in all) r.inLevel(values),
    ];
    if (results.contains(false)) return false;
    if (results.contains(null)) return null;
    return true;
  }

  bool? _own(Map<String, int?> values) {
    final watch = this.watch!;
    final v = values[watch];
    if (v == null) return null;
    if (max != null || atMost != null) {
      if (max != null && v > max!) return false;
      if (atMost == null) return true;
      final limit = values[atMost];
      return limit == null ? null : v <= limit;
    }
    if (levelValues.isNotEmpty) return levelValues.contains(v);
    if (menuValues.isNotEmpty) return !menuValues.contains(v);
    return null;
  }

  factory SceneRule.fromJson(Map<String, dynamic> j) => SceneRule(
    watch: j['watch'] as String?,
    levelValues: _ints(j['levelValues']),
    menuValues: _ints(j['menuValues']),
    max: _parseInt(j['max']),
    atMost: j['atMost'] as String?,
    holdMs: (j['holdMs'] as num?)?.toInt() ?? 0,
    all: j['all'] is List
        ? [
            for (final e in j['all'] as List)
              if (e is Map) SceneRule.fromJson(e.cast<String, dynamic>()),
          ]
        : const [],
  );

  static List<int> _ints(Object? v) =>
      v is List ? v.map(_parseInt).whereType<int>().toList() : const [];
}

/// [SceneRule.holdMs] over time: true while the rule holds and for
/// [holdMs] after it last held, else what the rule says.
class SceneHold {
  SceneHold(this.holdMs);

  final int holdMs;
  DateTime? _lastIn;

  bool? apply(bool? raw, DateTime now) {
    if (raw == true) {
      _lastIn = now;
      return true;
    }
    final last = _lastIn;
    if (holdMs > 0 && last != null && now.difference(last).inMilliseconds < holdMs) {
      return true;
    }
    return raw;
  }
}

int? _parseInt(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  final s = v.toString().trim().replaceFirst(RegExp(r'^(0x|\$)'), '');
  if (s.isEmpty || s.toUpperCase() == 'TODO') return null;
  return int.tryParse(s, radix: 16);
}

List<String> _strings(Object? v) =>
    v is List ? v.map((e) => e.toString()).toList() : const [];
