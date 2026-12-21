/// Whether the built-in emulator holds a RetroAchievements login.
class RaLoginStatus {
  const RaLoginStatus({required this.loggedIn, this.user});

  static const loggedOut = RaLoginStatus(loggedIn: false);

  final bool loggedIn;
  final String? user;
}
