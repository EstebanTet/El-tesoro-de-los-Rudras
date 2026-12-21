/// ISS Deluxe (USA) team names by the team ID in RAM ($7E0DA0 / $7E0EA0).
/// IDs are even (index * 2). Names as in the game, not translated.
///
/// Source: Yoshifanatic1/International-Superstar-Soccer-Deluxe-SNES-Disassembly
/// @d5b0e975c25c266d1a92692a62cb18462807c679,
/// International_Superstar_Soccer_Deluxe/Misc_Defines_ISSD.asm L8-50.
const issdTeams = [
  'Italy', 'Holland', 'England', 'Norway', 'Spain', 'Ireland', 'Portugal',
  'Denmark', 'Germany', 'France', 'Belgium', 'Sweden', 'Romania', 'Bulgaria',
  'Russia', 'Switzerland', 'Greece', 'Croatia', 'Austria', 'Wales',
  'Scotland', 'North. Ireland', 'Czech Rep.', 'Poland', 'Japan',
  'South Korea', 'Turkey', 'Nigeria', 'Cameroon', 'Morocco', 'Brazil',
  'Argentina', 'Colombia', 'Mexico', 'USA', 'Uruguay', 'All Star',
  'Euro Star A', 'Euro Star B', 'Asian Star', 'African Star',
  'All American Star', 'Challenge Mode',
];

/// Name for a team ID, or null when unknown or out of range.
String? issdTeamName(int? id) {
  if (id == null || id.isOdd) return null;
  final i = id ~/ 2;
  return i < issdTeams.length ? issdTeams[i] : null;
}
