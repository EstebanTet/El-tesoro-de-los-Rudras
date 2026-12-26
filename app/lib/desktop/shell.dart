import 'dart:convert';
import 'dart:io';

/// What the app asks of the rest of the computer.
abstract final class Shell {
  static final env = Platform.environment;

  /// Opened from Steam, on the desktop or in its own full-screen mode.
  static bool get steam => env.containsKey('SteamAppId') || env.containsKey('SteamGameId') || env.containsKey('SteamOverlayGameId');

  static Future<bool> _run(String program, List<String> arguments) async {
    try {
      // Without what Steam and the AppImage put for this app alone.
      final clean = Map.of(env)..removeWhere((k, _) => const {'LD_PRELOAD', 'LD_LIBRARY_PATH', 'APPDIR', 'APPIMAGE', 'ARGV0', 'GDK_PIXBUF_MODULE_FILE', 'GTK_PATH', 'GSETTINGS_SCHEMA_DIR'}.contains(k));
      await Process.start(program, arguments, environment: clean, includeParentEnvironment: false, mode: ProcessStartMode.detached);
      return true;
    } on ProcessException {
      return false;
    }
  }

  static Future<bool> keyboard() async => steam && await _run('steam', ['steam://open/keyboard']);

  static Future<bool> open(String url) async => steam && await _run('steam', ['steam://openurl/$url']) || await _run('xdg-open', [url]);
}

/// The last version in GitHub that has something for Linux.
class Release {
  const Release(this.version, this.page, this.news);
  final String version, page, news;

  static const latest = 'https://api.github.com/repos/EstebanTet/El-tesoro-de-los-Rudras/releases/latest';

  static Release? parse(String answer, String language) {
    final all = jsonDecode(answer) as Map<String, dynamic>;
    final version = RegExp(r'\d+(\.\d+)+').firstMatch('${all['tag_name']}')?.group(0);
    final files = [for (final a in all['assets'] as List<dynamic>? ?? const []) '${(a as Map)['name']}'.toLowerCase()];
    if (version == null || !files.any((f) => f.endsWith('.appimage'))) return null;
    final body = '${all['body'] ?? ''}';
    String? line(String mark) => RegExp('\\*\\*$mark\\*\\*\\s*(.+)').firstMatch(body)?.group(1)?.trim();
    final news = (language == 'es' ? line('En breve:') : line('In short:')) ?? '';
    return Release(version, '${all['html_url']}', news);
  }

  static bool newer(String one, String other) {
    List<int> parts(String v) => [for (final p in v.split('.')) int.tryParse(p) ?? 0, 0, 0, 0];
    final a = parts(one), b = parts(other);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  /// Null when there is none for Linux; throws without internet.
  static Future<Release?> look(String language) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(latest));
      request.headers.set('User-Agent', 'Rudras');
      final answer = await request.close();
      final text = await answer.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (answer.statusCode != 200) throw const HttpException('no answer');
      return parse(text, language);
    } finally {
      client.close(force: true);
    }
  }
}
