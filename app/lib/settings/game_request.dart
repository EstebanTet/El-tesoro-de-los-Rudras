/// Links for asking the author to support a new game: a prefilled GitHub
/// issue form (`.github/ISSUE_TEMPLATE/game_request.yml`). Sending it needs a
/// GitHub account; the app holds no token and posts nothing itself.
class GameRequest {
  GameRequest._();

  static const repo = 'https://github.com/zhelon/DSnes';
  static const template = 'game_request.yml';

  /// New-issue URL with the game's name in the title and the form's `game`
  /// field. [game] may be empty (the user types it on GitHub).
  static Uri issueUrl(String game) {
    final name = game.trim();
    return Uri.parse('$repo/issues/new').replace(queryParameters: {
      'template': template,
      'title': name.isEmpty ? '[Game request] ' : '[Game request] $name',
      if (name.isNotEmpty) 'game': name,
    });
  }
}
