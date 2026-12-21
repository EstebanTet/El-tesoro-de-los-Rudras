import 'package:flutter/services.dart';

/// Secrets kept encrypted with an Android Keystore key (`SecretStore.kt`),
/// outside get_storage. Top engine only.
class SecretStore {
  const SecretStore();

  static const _channel = MethodChannel('com.sebappz.dsnes/secrets');
  static const raApiKey = 'ra_api_key';
  static const raUser = 'ra_user';

  Future<String?> read(String name) async {
    try {
      return await _channel.invokeMethod<String>('get', {'name': name});
    } on MissingPluginException {
      return null;
    }
  }

  /// null or empty deletes. Returns false when the value was not stored.
  Future<bool> write(String name, String? value) async {
    try {
      return await _channel.invokeMethod<bool>('set', {'name': name, 'value': value}) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }
}
