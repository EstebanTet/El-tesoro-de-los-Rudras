/// One ROM of the game (.sfc, .smc, or .zip).
class GameEntry {
  const GameEntry({
    required this.fileName,
    required this.ext,
    required this.uri,
    required this.size,
    this.innerName,
    this.isGame = false,
  });

  /// File name in the folder, with extension.
  final String fileName;
  final String ext;

  /// content:// URI (Storage Access Framework).
  final String uri;
  final int size;

  /// For zips: the ROM file inside.
  final String? innerName;

  /// The ROM says it is this game (RudraRom.kt), whatever its file is called.
  final bool isGame;

  bool get isZip => ext == 'zip';

  /// Every name the running game may report (zip name and the ROM inside).
  List<String> get names => {
        stripExtension(fileName),
        if (innerName != null) stripExtension(innerName!),
      }.toList();

  factory GameEntry.fromMap(Map m) => GameEntry(
        fileName: m['name'] as String,
        ext: (m['ext'] as String? ?? '').toLowerCase(),
        uri: m['uri'] as String,
        size: (m['size'] as num?)?.toInt() ?? 0,
        innerName: m['innerName'] as String?,
        isGame: m['isGame'] as bool? ?? false,
      );

  static String stripExtension(String name) {
    final i = name.lastIndexOf('.');
    return i <= 0 ? name : name.substring(0, i);
  }
}
