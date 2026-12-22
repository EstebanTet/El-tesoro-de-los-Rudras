import 'package:flutter/services.dart';

import 'game_entry.dart';

/// Folder chosen in the system picker.
class PickedFolder {
  const PickedFolder({required this.uri, this.path, this.label});
  final String uri;
  final String? path;
  final String? label;
}

class RetroArchInstall {
  const RetroArchInstall(this.package, this.label);
  final String package;
  final String label;
}

/// Dart side of `LibraryBridge.kt` (channel `com.sebappz.dsnes/library`).
class LibraryBridge {
  const LibraryBridge();

  static const _channel = MethodChannel('com.sebappz.dsnes/library');

  Future<PickedFolder?> pickFolder() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('pickFolder');
    if (m == null) return null;
    return PickedFolder(
      uri: m['uri'] as String,
      path: m['path'] as String?,
      label: m['label'] as String?,
    );
  }

  Future<List<GameEntry>> scan(String treeUri) async {
    final list =
        await _channel.invokeListMethod<Map>('scanFolder', {'uri': treeUri}) ?? [];
    return list.map(GameEntry.fromMap).toList();
  }

  /// The game inside a private build (OwnGame.kt); null in the app that is shared.
  Future<GameEntry?> ownGame() async {
    try {
      final map = await _channel.invokeMethod<Map>('ownGame');
      return map == null ? null : GameEntry.fromMap(map);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Whether another app opened a ROM that has not been taken yet.
  Future<bool> hasOpenedRom() async =>
      await _channel.invokeMethod<bool>('hasOpenedRom') ?? false;

  /// Where the player asked to go on leaving the game (`library` or
  /// `settings`) when this window was not there to be told; once.
  Future<String?> takeLeftFor() async {
    try {
      return await _channel.invokeMethod<String>('takeLeftFor');
    } on MissingPluginException {
      return null;
    }
  }

  /// ROM another app opened with VIEW, once; null when there is none.
  /// [error] is a translation key when the file is not a SNES ROM.
  Future<({GameEntry? game, String? error})> takeOpenedRom() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('takeOpenedRom');
    if (m == null) return (game: null, error: null);
    final error = m['error'] as String?;
    return (game: error == null ? GameEntry.fromMap(m) : null, error: error);
  }

  /// Calls [onOpened] when a ROM is opened while DSnes is already running.
  /// Calls [onLeftGame] when the player leaves the game, with where to.
  void listenOpenedRom(void Function() onOpened, {void Function(String place)? onLeftGame}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'romOpened') onOpened();
      if (call.method == 'leftGame') onLeftGame?.call(call.arguments as String);
    });
  }

  /// Image chosen in the system picker (gallery, files, Drive...), or null
  /// when cancelled.
  Future<Uint8List?> pickImage() => _channel.invokeMethod<Uint8List>('pickImage');

  Future<Uint8List?> readBytes(String uri) =>
      _channel.invokeMethod<Uint8List>('readBytes', {'uri': uri});

  /// RetroAchievements MD5 of the ROM (inside the zip for .zip files).
  Future<String?> hashRom(GameEntry g) =>
      _channel.invokeMethod<String>('hashRom', {'uri': g.uri, 'zip': g.isZip});

  Future<List<RetroArchInstall>> retroArchPackages() async {
    try {
      final list = await _channel.invokeListMethod<Map>('retroArchPackages') ?? [];
      return list
          .map((m) => RetroArchInstall(m['package'] as String, m['label'] as String))
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }

  /// Launches [path] in RetroArch. Returns null or an error code (a
  /// translation key).
  /// [uri] (the library's content URI) is remembered natively so the bottom
  /// screen can read graphics from the ROM (LastGame.kt).
  Future<String?> launch({
    required String path,
    required String package,
    required String core,
    String? corePath,
    String? uri,
    bool zip = false,
  }) =>
      _channel.invokeMethod<String>('launch', {
        'path': path,
        'uri': uri,
        'zip': zip,
        'package': package,
        'core': core,
        'corePath': corePath,
      });

  /// Plays [g] in the in-app emulator (bsnes, phase 5.0). [errorText] is
  /// shown natively if the core cannot load the ROM. Returns null or an error
  /// code (a translation key).
  /// With [showBottom], the emulator shows the bottom screen with [config]
  /// (`AppConfig.encode()`). [texts] are the translated strings of the pause
  /// menu (`emu_menu_*`, `emu_state_*`).
  Future<String?> playInternal(
    GameEntry g, {
    required String errorText,
    required bool showBottom,
    required String config,
    required Map<String, String> texts,
    bool showStats = false,
    Map<int, int> keys = const {},
    String? phoneLayout,
    bool inlinePanel = false,
    int fastForwardVolume = 100,
    bool touchDiagonals = true,
    double? gameTop,
    double? padTop,
    String? shader,
    bool shaderBottom = true,
  }) =>
      _channel.invokeMethod<String>('playInternal', {
        'uri': g.uri,
        'zip': g.isZip,
        'errorText': errorText,
        'showBottom': showBottom,
        'config': config,
        'texts': texts,
        'showStats': showStats,
        'keys': {for (final e in keys.entries) '${e.key}': e.value},
        'phoneLayout': phoneLayout,
        'inlinePanel': inlinePanel,
        'fastForwardVolume': fastForwardVolume,
        'touchDiagonals': touchDiagonals,
        'gameTop': gameTop ?? -1.0,
        'padTop': padTop ?? -1.0,
        'shader': shader,
        'shaderBottom': shaderBottom,
      });
}
