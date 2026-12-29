import 'package:get_storage/get_storage.dart';

/// The prefixes, roots and suffixes the player has kept. They are of the app and not of a saved game:
/// all of them see the same ones, until they are taken out.
class RudraOwnParts {
  RudraOwnParts({Future<List?> Function()? read, Future<void> Function(List)? write})
      : _read = read ?? usual.$1,
        _write = write ?? usual.$2;

  /// Where they are kept. On a PC, with the rest of what the player has chosen (Game).
  static (Future<List?> Function(), Future<void> Function(List)) usual = (_stored, _store);

  static const _file = 'rudra_parts', _key = 'own';
  static Future<List?> _stored() async {
    await GetStorage.init(_file);
    return GetStorage(_file).read<List>(_key);
  }

  static Future<void> _store(List all) => GetStorage(_file).write(_key, all);

  final Future<List?> Function() _read;
  final Future<void> Function(List) _write;

  /// In the order of the maker: prefixes, roots and suffixes.
  final List<List<String>> all = [[], [], []];

  Future<void> load() async {
    final kept = await _read();
    for (var i = 0; i < all.length; i++) {
      final some = kept != null && i < kept.length ? kept[i] : null;
      all[i] = some is List ? {...some.whereType<String>(), ...all[i]}.toList() : all[i];
    }
  }

  void add(int at, String piece) {
    if (piece.isEmpty || all[at].contains(piece)) return;
    all[at].add(piece);
    _write(all);
  }

  void remove(int at, String piece) {
    if (all[at].remove(piece)) _write(all);
  }
}
