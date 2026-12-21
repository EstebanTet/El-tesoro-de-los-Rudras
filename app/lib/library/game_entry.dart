/// One ROM found in the library folder (.sfc, .smc, or .zip).
class GameEntry {
  const GameEntry({
    required this.fileName,
    required this.ext,
    required this.uri,
    required this.path,
    required this.size,
    this.innerName,
    this.localCoverUri,
    this.patches = const [],
    this.msu1 = false,
    this.profileId,
    this.profileTitle,
  });

  /// File name in the folder, with extension.
  final String fileName;
  final String ext;

  /// content:// URI (Storage Access Framework).
  final String uri;

  /// Filesystem path for RetroArch; null when the folder has none.
  final String? path;
  final int size;

  /// For zips: the ROM file inside (often the clean No-Intro name).
  final String? innerName;

  /// Image next to the ROM with the same base name, if any.
  final String? localCoverUri;

  /// Soft patches next to the ROM with the same name (ips/bps/ups), which
  /// RetroArch applies at load time.
  final List<String> patches;

  /// `<name>.msu` next to the ROM: an MSU-1 pack (CD-quality audio).
  final bool msu1;

  /// MSU-1 needs the ROM unzipped next to its .msu/.pcm files.
  bool get msu1NeedsUnzip => msu1 && isZip;
  bool get hasMods => patches.isNotEmpty || msu1;

  /// Matching DSnes profile (bottom-screen support).
  final String? profileId;
  final String? profileTitle;

  bool get isCompatible => profileId != null;
  bool get isZip => ext == 'zip';

  /// Name shown in the grid and used for cover lookup: the ROM name without
  /// extension (inside the zip when there is one).
  String get title => stripExtension(innerName ?? fileName);

  /// Every name worth matching against (zip name and the ROM inside).
  List<String> get names => {
        stripExtension(fileName),
        if (innerName != null) stripExtension(innerName!),
      }.toList();

  GameEntry withProfile(String? id, String? title) => GameEntry(
        fileName: fileName,
        ext: ext,
        uri: uri,
        path: path,
        size: size,
        innerName: innerName,
        localCoverUri: localCoverUri,
        patches: patches,
        msu1: msu1,
        profileId: id,
        profileTitle: title,
      );

  factory GameEntry.fromMap(Map m) => GameEntry(
        fileName: m['name'] as String,
        ext: (m['ext'] as String? ?? '').toLowerCase(),
        uri: m['uri'] as String,
        path: m['path'] as String?,
        size: (m['size'] as num?)?.toInt() ?? 0,
        innerName: m['innerName'] as String?,
        localCoverUri: m['localCoverUri'] as String?,
        patches: ((m['patches'] as List?) ?? const []).map((e) => '$e').toList(),
        msu1: m['msu1'] as bool? ?? false,
      );

  static String stripExtension(String name) {
    final i = name.lastIndexOf('.');
    return i <= 0 ? name : name.substring(0, i);
  }
}
