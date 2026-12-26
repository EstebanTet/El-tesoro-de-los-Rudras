import 'dart:convert';
import 'dart:io';

/// Where everything is. The player's things are in ~/.local/share/rudras.
class Places {
  Places._(this.data, this.cache, this.inside);

  factory Places.usual() {
    final env = Platform.environment, home = env['HOME'] ?? '/tmp';
    String base(String variable, String usual) => (env[variable] ?? '').startsWith('/') ? env[variable]! : '$home/$usual';
    return Places._('${base('XDG_DATA_HOME', '.local/share')}/rudras', '${base('XDG_CACHE_HOME', '.cache')}/rudras',
        '${File(Platform.resolvedExecutable).parent.path}/data')
      ..make();
  }

  factory Places.at(String data) => Places._(data, '$data/cache', '$data/inside')..make();

  final String data, cache;

  /// What comes with the app: filters, cheats, patches and, in a build of one's own, the game.
  final String inside;

  String get home => Platform.environment['HOME'] ?? '/';
  String get roms => '$data/rom';
  String get saves => '$data/saves';
  String get states => '$data/states';
  String get maps => '$data/maps';
  String get system => '$data/system';

  void make() {
    for (final d in [roms, saves, states, maps, system, cache]) {
      Directory(d).createSync(recursive: true);
    }
  }
}

/// What the player has chosen, in one file.
class Store {
  Store(this._file) {
    try {
      _all = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
    } on Object {
      _all = {};  // the first time, or damaged
    }
  }

  final File _file;
  late final Map<String, dynamic> _all;

  T get<T extends Object>(String key, T usual) => switch (_all[key]) { final T value => value, _ => usual };
  T? find<T>(String key) => switch (_all[key]) { final T value => value, _ => null };
  List<String> list(String key) => [for (final v in get<List<dynamic>>(key, const [])) '$v'];

  void set(String key, Object? value) {
    value == null ? _all.remove(key) : _all[key] = value;
    try {
      File('${_file.path}.tmp')
        ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(_all), flush: true)
        ..renameSync(_file.path);
    } on FileSystemException {
      // It stays as chosen until the app closes.
    }
  }
}
