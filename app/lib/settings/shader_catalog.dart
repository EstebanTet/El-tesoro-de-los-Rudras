import 'package:flutter/services.dart';

/// One shader preset the built-in emulator can run.
class ShaderEntry {
  const ShaderEntry({
    required this.id,
    required this.name,
    required this.bundled,
  });

  final String id;
  final String name;
  final bool bundled;

  factory ShaderEntry.fromMap(Map m) => ShaderEntry(
    id: m['id'] as String,
    name: m['name'] as String,
    bundled: m['bundled'] as bool? ?? false,
  );
}

/// The presets on the device and the result of an import.
class ShaderCatalog {
  const ShaderCatalog({this.available = false, this.items = const []});

  /// The presets come back from the engine side in any order; the list is shown by name.
  factory ShaderCatalog.fromMap(Map m) {
    final items = (m['items'] as List? ?? const [])
        .map((e) => ShaderEntry.fromMap(e as Map))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return ShaderCatalog(available: m['available'] as bool? ?? false, items: items);
  }

  static const _defaultId = 'bundled/sharp-bilinear';

  /// False when the app has no shader runtime (librashader) for this device.
  final bool available;
  final List<ShaderEntry> items;

  /* Sorting the list by name must not change what turning shaders on picks first. */
  String? get defaultId {
    if (items.isEmpty) return null;
    return items.any((e) => e.id == _defaultId) ? _defaultId : items.first.id;
  }
}

/// Result of loading a folder: the [presets] found in it (ids), or an [error] translation key.
class ShaderImportResult {
  const ShaderImportResult({this.presets = const [], this.error});

  final List<String> presets;
  final String? error;
}

/// Top engine side of `ShaderStore.kt`.
class ShaderCatalogBridge {
  static const _channel = MethodChannel('com.sebappz.dsnes/shaders');

  Future<ShaderCatalog> list() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('list');
      if (m == null) return const ShaderCatalog();
      return ShaderCatalog.fromMap(m);
    } on MissingPluginException {
      return const ShaderCatalog();
    } on PlatformException {
      return const ShaderCatalog();
    }
  }

  /// Asks for a folder with Slang presets (and the files they use) and copies it.
  /// Null when the user cancels.
  Future<ShaderImportResult?> importFolder() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('import');
    if (m == null) return null;
    return ShaderImportResult(
      presets: (m['presets'] as List? ?? const []).cast<String>(),
      error: m['error'] as String?,
    );
  }

  /// Drops the folder just loaded, when the user gives up choosing a preset from it.
  Future<void> cancelImport() => _channel.invokeMethod<void>('cancelImport');

  /// Makes [id] (a preset of the folder just loaded) the one kept in the list.
  Future<bool> setCustom(String id) async =>
      await _channel.invokeMethod<bool>('setCustom', {'id': id}) ?? false;
}
