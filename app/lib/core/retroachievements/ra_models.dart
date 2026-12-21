/// Data from the RetroAchievements Web API (https://api-docs.retroachievements.org).
/// Field names follow the raw HTTP responses (PascalCase).
library;

const raSite = 'https://retroachievements.org';
const raMedia = 'https://media.retroachievements.org';

/// Image paths in responses are relative ("/Images/067895.png").
String raImageUrl(String? path) =>
    path == null || path.isEmpty ? '' : (path.startsWith('http') ? path : '$raMedia$path');

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String? _str(Object? v) => v == null ? null : (v is String ? (v.isEmpty ? null : v) : '$v');

class RaProfile {
  const RaProfile({
    required this.user,
    required this.totalPoints,
    required this.softcorePoints,
    this.userPic,
    this.lastGameId,
    this.richPresence,
  });

  final String user;
  final int totalPoints;
  final int softcorePoints;
  final String? userPic;
  final int? lastGameId;
  final String? richPresence;

  factory RaProfile.fromJson(Map<String, dynamic> j) => RaProfile(
        user: _str(j['User']) ?? '',
        totalPoints: _int(j['TotalPoints']),
        softcorePoints: _int(j['TotalSoftcorePoints']),
        userPic: _str(j['UserPic']),
        lastGameId: j['LastGameID'] == null ? null : _int(j['LastGameID']),
        richPresence: _str(j['RichPresenceMsg']),
      );
}

/// One entry of API_GetGameList.
class RaGameListEntry {
  const RaGameListEntry(this.id, this.title, this.numAchievements,
      [this.hashes = const []]);
  final int id;
  final String title;
  final int numAchievements;

  /// Supported ROM hashes (MD5, lower case); present with `h=1`.
  final List<String> hashes;

  factory RaGameListEntry.fromJson(Map<String, dynamic> j) => RaGameListEntry(
        _int(j['ID']),
        _str(j['Title']) ?? '',
        _int(j['NumAchievements']),
        ((j['Hashes'] as List?) ?? const []).map((h) => '$h'.toLowerCase()).toList(),
      );

  Map<String, dynamic> toJson() =>
      {'ID': id, 'Title': title, 'NumAchievements': numAchievements, 'Hashes': hashes};
}

class RaAchievement {
  const RaAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.points,
    required this.badgeName,
    required this.displayOrder,
    this.dateEarned,
    this.dateEarnedHardcore,
    this.type,
  });

  final int id;
  final String title;
  final String description;
  final int points;
  final String badgeName;
  final int displayOrder;
  final String? dateEarned;
  final String? dateEarnedHardcore;

  /// "progression", "win_condition", "missable" or null.
  final String? type;

  bool get earned => dateEarned != null || dateEarnedHardcore != null;
  bool get earnedHardcore => dateEarnedHardcore != null;

  String get badgeUrl => '$raMedia/Badge/$badgeName${earned ? '' : '_lock'}.png';

  factory RaAchievement.fromJson(Map<String, dynamic> j) => RaAchievement(
        id: _int(j['ID']),
        title: _str(j['Title']) ?? '',
        description: _str(j['Description']) ?? '',
        points: _int(j['Points']),
        badgeName: _str(j['BadgeName']) ?? '',
        displayOrder: _int(j['DisplayOrder']),
        dateEarned: _str(j['DateEarned']),
        dateEarnedHardcore: _str(j['DateEarnedHardcore']),
        type: _str(j['type']),
      );
}

/// API_GetGameInfoAndUserProgress.
class RaGameProgress {
  const RaGameProgress({
    required this.id,
    required this.title,
    required this.achievements,
    this.imageIcon,
  });

  final int id;
  final String title;
  final String? imageIcon;

  /// Sorted: earned last, then by DisplayOrder (what is left to do first).
  final List<RaAchievement> achievements;

  int get total => achievements.length;
  int get earned => achievements.where((a) => a.earned).length;
  int get earnedHardcore => achievements.where((a) => a.earnedHardcore).length;
  int get points => achievements.fold(0, (s, a) => s + a.points);
  int get earnedPoints =>
      achievements.where((a) => a.earned).fold(0, (s, a) => s + a.points);

  factory RaGameProgress.fromJson(Map<String, dynamic> j) {
    // A map keyed by achievement id; an empty set may come back as [].
    final raw = j['Achievements'];
    final values = raw is Map ? raw.values : (raw is List ? raw : const []);
    final list = values
        .whereType<Map>()
        .map((m) => RaAchievement.fromJson(m.cast<String, dynamic>()))
        .toList()
      ..sort((a, b) {
        if (a.earned != b.earned) return a.earned ? 1 : -1;
        final o = a.displayOrder.compareTo(b.displayOrder);
        return o != 0 ? o : a.id.compareTo(b.id);
      });
    return RaGameProgress(
      id: _int(j['ID']),
      title: _str(j['Title']) ?? '',
      imageIcon: _str(j['ImageIcon']),
      achievements: list,
    );
  }
}

/// Pictures of a game from API_GetGame, as full URLs (empty when missing).
class RaGameImages {
  const RaGameImages({required this.boxArt, required this.title, required this.inGame});
  final String boxArt;
  final String title;
  final String inGame;

  factory RaGameImages.fromJson(Map<String, dynamic> j) => RaGameImages(
        boxArt: raImageUrl(_str(j['ImageBoxArt'])),
        title: raImageUrl(_str(j['ImageTitle'])),
        inGame: raImageUrl(_str(j['ImageIngame'])),
      );
}
