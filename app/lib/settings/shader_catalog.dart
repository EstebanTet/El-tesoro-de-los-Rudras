import 'package:flutter/services.dart';

/// Result of loading a folder: the [presets] found in it (ids), or an [error] translation key.
class ShaderImportResult {
  const ShaderImportResult({this.presets = const [], this.error});

  final List<String> presets;
  final String? error;
}

/// Top engine side of `ShaderStore.kt`.
class ShaderCatalogBridge {
  static const _channel = MethodChannel('com.sebappz.dsnes/shaders');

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
