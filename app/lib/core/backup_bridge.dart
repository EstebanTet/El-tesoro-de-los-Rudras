import 'package:flutter/services.dart';

/// What a `.rudras` backup holds, read from its manifest.
class BackupSummary {
  const BackupSummary({
    required this.appVersion,
    required this.created,
    required this.saves,
    required this.states,
    required this.settings,
  });

  final String appVersion;
  final DateTime? created;
  final int saves;
  final int states;
  final int settings;

  factory BackupSummary.fromMap(Map<Object?, Object?> m) {
    int n(Object? v) => v is num ? v.toInt() : 0;
    final ms = n(m['created']);
    return BackupSummary(
      appVersion: (m['appVersion'] as String?) ?? '',
      created: ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : null,
      saves: n(m['saves']),
      states: n(m['states']),
      settings: n(m['settings']),
    );
  }
}

/// Why a backup step failed; [code] matches the native error codes and the
/// `backup_error_<code>` translation keys.
class BackupException implements Exception {
  const BackupException(this.code);
  final String code;

  static const known = {
    'not_dsnes',
    'newer_format',
    'needs_password',
    'bad_password',
    'corrupt',
    'failed',
  };

  factory BackupException.from(PlatformException e) =>
      BackupException(known.contains(e.code) ? e.code : 'failed');

  @override
  String toString() => 'BackupException($code)';
}

/// The automatic backup folder, if one is chosen.
class AutoBackupFolder {
  const AutoBackupFolder({this.uri, this.last});
  final String? uri;
  final DateTime? last;

  /// Readable folder name from the tree URI ("primary:Backups/Rudras" -> "Backups/Rudras").
  String? get label {
    final u = uri;
    if (u == null) return null;
    final id = Uri.decodeComponent(u.split('/tree/').last);
    final i = id.indexOf(':');
    final path = i < 0 ? id : id.substring(i + 1);
    return path.isEmpty ? id : path;
  }
}

/// Native backups (`DsnesBackup.kt`, channel `com.sebappz.dsnes/backup`).
class BackupBridge {
  const BackupBridge([
    this._channel = const MethodChannel('com.sebappz.dsnes/backup'),
  ]);
  final MethodChannel _channel;

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw BackupException.from(e);
    } on MissingPluginException {
      throw const BackupException('failed');
    }
  }

  /// Asks where to save and writes the backup. Null when cancelled, else
  /// counts by kind (saves, states, settings).
  Future<Map<String, int>?> export({String? password}) async {
    final r = await _call<Map<Object?, Object?>>('export', {
      if (password != null && password.isNotEmpty) 'password': password,
    });
    return r?.map((k, v) => MapEntry(k as String, (v as num).toInt()));
  }

  /// Lets the player pick a backup file; its URI, or null when cancelled.
  Future<String?> pickImport() => _call<String>('pickImport');

  Future<BackupSummary> inspect(String uri, {String? password}) async {
    final r = await _call<Map<Object?, Object?>>('inspect', {
      'uri': uri,
      'password': password,
    });
    if (r == null) throw const BackupException('failed');
    return BackupSummary.fromMap(r);
  }

  Future<void> restore(String uri, {String? password}) =>
      _call<void>('restore', {'uri': uri, 'password': password});

  /// Starts the app again so both screens read the restored settings.
  Future<void> restart() => _call<void>('restart');

  Future<AutoBackupFolder> autoFolder() async {
    final r = await _call<Map<Object?, Object?>>('autoFolder');
    final last = (r?['last'] as num?)?.toInt();
    return AutoBackupFolder(
      uri: r?['uri'] as String?,
      last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }

  /// Folder picker for the automatic backup; false when cancelled.
  Future<bool> pickAutoFolder() async =>
      await _call<String>('pickAutoFolder') != null;

  Future<void> clearAutoFolder() => _call<void>('clearAutoFolder');

  Future<void> autoBackupNow() => _call<void>('autoBackupNow');
}
