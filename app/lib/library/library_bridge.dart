import 'package:flutter/services.dart';

import 'game_entry.dart';

/// Folder chosen in the system picker.
class PickedFolder {
  const PickedFolder({required this.uri, this.label});
  final String uri;
  final String? label;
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

  /// Where the player asked to go on leaving the game (`library` or
  /// `settings`) when this window was not there to be told; once.
  Future<String?> takeLeftFor() async {
    try {
      return await _channel.invokeMethod<String>('takeLeftFor');
    } on MissingPluginException {
      return null;
    }
  }

  /// `es`, `en` or `ja`: the one the game was played in last.
  Future<String?> gameLanguage() async {
    try {
      return await _channel.invokeMethod<String>('gameLanguage');
    } on MissingPluginException {
      return null;
    }
  }

  /// The language to play in from now on, if its patch is there.
  Future<void> chooseLanguage(String code) async {
    try {
      await _channel.invokeMethod<void>('chooseLanguage', {'code': code});
    } on MissingPluginException {
      return;
    }
  }

  /// Calls [onLeftGame] when the player leaves the game, with where to.
  void listenLeftGame(void Function(String place) onLeftGame) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'leftGame') onLeftGame(call.arguments as String);
    });
  }

  /// RetroAchievements MD5 of the ROM (inside the zip for .zip files).
  Future<String?> hashRom(GameEntry g) =>
      _channel.invokeMethod<String>('hashRom', {'uri': g.uri, 'zip': g.isZip});

  /// Plays [g] in the emulator. [errorText] is
  /// shown natively if the core cannot load the ROM. Returns null or an error
  /// code (a translation key).
  /// With [showBottom], the emulator shows the bottom screen with [config]
  /// (`AppConfig.encode()`). [texts] are the translated strings of the pause
  /// menu (`emu_menu_*`, `emu_state_*`); [textsFor], those for a game in that language.
  Future<String?> playInternal(
    GameEntry g, {
    required String errorText,
    required bool showBottom,
    required String config,
    required Map<String, String> texts,
    Map<String, Map<String, String>> textsFor = const {},
    Map<int, int> keys = const {},
    String? phoneLayout,
    bool inlinePanel = false,
    int fastForwardVolume = 100,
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
        'textsFor': textsFor,
        'keys': {for (final e in keys.entries) '${e.key}': e.value},
        'phoneLayout': phoneLayout,
        'inlinePanel': inlinePanel,
        'fastForwardVolume': fastForwardVolume,
        'shader': shader,
        'shaderBottom': shaderBottom,
      });
}
