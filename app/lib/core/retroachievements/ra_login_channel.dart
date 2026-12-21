import 'package:flutter/services.dart';

import 'ra_login_result.dart';
import 'ra_login_status.dart';

/// Client of the `com.sebappz.dsnes/ra` channel: the built-in emulator logs
/// in to RetroAchievements natively, so the password goes only through
/// [login] and never comes back.
class RaLoginChannel {
  const RaLoginChannel([
    this._channel = const MethodChannel('com.sebappz.dsnes/ra'),
  ]);

  final MethodChannel _channel;

  static const _unknownError = 'ra_error_server';

  /* Engines without the channel (or a host that does not answer) read as
     logged out. */
  Future<RaLoginStatus> status() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('status');
      if (map == null) return RaLoginStatus.loggedOut;
      final user = map['user'];
      return RaLoginStatus(
        loggedIn: map['loggedIn'] == true,
        user: user is String ? user : null,
      );
    } on PlatformException {
      return RaLoginStatus.loggedOut;
    } on MissingPluginException {
      return RaLoginStatus.loggedOut;
    }
  }

  Future<RaLoginResult> login(String user, String password) async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('login', {
        'user': user,
        'password': password,
      });
      final error = map?['error'];
      if (map?['ok'] == true) return const RaLoginResult(ok: true);
      return RaLoginResult(
        ok: false,
        error: error is String ? error : _unknownError,
      );
    } on PlatformException {
      return const RaLoginResult(ok: false, error: _unknownError);
    } on MissingPluginException {
      return const RaLoginResult(ok: false, error: _unknownError);
    }
  }

  Future<void> logout() async {
    try {
      await _channel.invokeMethod<void>('logout');
    } on PlatformException {
      // Nothing to undo: the token is cleared natively on the next login.
    } on MissingPluginException {
      // Same as above.
    }
  }
}
