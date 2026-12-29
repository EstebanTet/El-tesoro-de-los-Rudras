import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../i18n/app_translations.dart';
import '../profiles/rudra/rudra_own_parts.dart';
import '../ui/app_theme.dart';
import 'backup.dart';
import 'channels.dart';
import 'choices.dart';
import 'menus.dart';
import 'native.dart';
import 'pad.dart';
import 'rom.dart';
import 'shell.dart';
import 'steer.dart';
import 'store.dart';

/// Where the buttons go.
enum Place { menus, tale, title, panel, game }

/// The game and everything around it: what EmulatorActivity.kt is on Android.
class Game extends ChangeNotifier {
  Game(this.places) : store = Store(File('${places.data}/settings.json')) {
    map = PadMap.from(store.get<Map<String, dynamic>>('pad', const {}));
    menus.onLeave = _menusLeft;
    RudraOwnParts.usual = (() async => store.find<List>('parts'), (all) async => store.set('parts', all));
    menus.addListener(_changed);
    tale.addListener(_changed);
  }

  final Places places;
  final Store store;
  final menus = Menus();
  final tale = Tale();
  final navigator = GlobalKey<NavigatorState>();
  late final steer = Steer(navigator, keyboard: _keyboard, close: () => showPanel(false));
  late PadMap map;
  late final _pad = Pad(map);
  late final _again = Again(_say);
  static const window = MethodChannel('rudras/window');

  static const slots = 6, _exit = 9;

  String version = '';
  int? texture;
  Language? language;
  List<Language> ready = [];
  bool atTitle = false, covered = true, panel = false, playing = false;
  String waiting = '', song = '', note = '';
  int titleAt = 0;
  Release? newer;

  bool _busy = false, _stopped = false, _active = true, _closing = false;
  Timer? _stage, _note, _recap, _tutorial;
  DateTime _opened = DateTime.now();
  Set<Act> _held = {}, _ignored = {};
  final _keys = <LogicalKeyboardKey>{};
  int _bits = 0, _sent = -1, _speed = 0;
  Offset _look = Offset.zero;
  bool _rewinding = false;
  (int, int) _size = (0, 0);
  List<Cheat> _cheats = const [];

  String get _name => 'Rudra no Hihou [${language!.name}]';
  File _state(int slot) => File('${places.states}/$_name.${slot < slots ? 'state${slot + 1}' : slot < _exit ? 'auto${slot - slots}' : 'exit'}');
  File get _save => File('${places.saves}/$_name.srm');
  int? get crc => language == null ? null : _crcs[language];
  final _crcs = <Language, int>{};

  Place get place => tale.isOpen
      ? Place.tale
      : menus.isOpen
          ? Place.menus
          : atTitle
              ? Place.title
              : panel
                  ? Place.panel
                  : Place.game;

  void _changed() {
    _place();
    notifyListeners();
  }

  // ---- opening and closing ----

  Future<void> open() async {
    _cheats = Cheat.load(File('${places.inside}/cheats/rudra.json'));
    window.setMethodCallHandler((call) async {
      if (call.method == 'active') _setActive(call.arguments == true);
      if (call.method == 'close') await quit();
    });
    texture = await window.invokeMethod<int>('texture').onError<MissingPluginException>((_, _) => null);
    for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigint]) {
      signal.watch().listen((_) => quit());
    }
    Native.fastVolume(30);
    Native.listenPad(_padChanged);
    FocusManager.instance.addEarlyKeyEventHandler(_key);
    _stage = Timer.periodic(const Duration(milliseconds: 80), (_) => _tick());
    _findVersions();
    if (ready.isEmpty) await _lookForRom();
    if (ready.isEmpty) return _askRom();
    _start(Language.of(store.find<String>('language')) ?? _usual);
    if (store.get('updates', true)) unawaited(_lookForUpdate());
  }

  void _findVersions() => ready = [for (final l in Language.values) if (File('${places.roms}/${l.fileName}').existsSync()) l];

  Language get _usual => Language.of(ui.PlatformDispatcher.instance.locale.languageCode) ?? Language.en;

  void _start(Language wanted) {
    language = ready.contains(wanted) ? wanted : ready.first;
    final rom = '${places.roms}/${language!.fileName}';
    _crcs[language!] ??= crc32(File(rom).readAsBytesSync());
    _setLocale();
    _wide();
    Native.mapFile('${places.maps}/$_name.map');
    Native.autosavePrefix('${places.states}/$_name.auto');
    Native.hush(true);
    Native.stageFiles(_stageFiles(), '${places.cache}/rudra-titles');
    atTitle = covered = true;
    playing = panel = _stopped = false;
    titleAt = 0;
    _opened = DateTime.now();
    if (!Native.start(rom, places.saves, places.system)) return tell('emu_load_failed'.tr);
    applyComforts();
    _colors();
    _filter();
    Native.pause(false);
    _speed = 0;
    _fast();
    _place();
    notifyListeners();
  }

  /// The music room is a state of the core, which another version may not read: old ones are dropped.
  String _stageFiles() {
    final own = 'rudra-$version', cache = Directory(places.cache);
    Directory('${places.cache}/rudra-titles').createSync(recursive: true);
    for (final d in cache.listSync().whereType<Directory>()) {
      final name = d.path.split('/').last;
      if (name.startsWith('rudra-') && name != own && name != 'rudra-titles') d.deleteSync(recursive: true);
    }
    Directory('${places.cache}/$own').createSync(recursive: true);
    return '${places.cache}/$own/${crc!.toRadixString(16).padLeft(8, '0')}';
  }

  /// Closes the game, does [between] once it has written its files, and starts it again.
  void _restart(Language wanted, [VoidCallback? between]) {
    if (_busy) return;
    _tutorial?.cancel();
    _recap?.cancel();
    menus.closeAll();
    Native.stop();
    between?.call();
    _start(wanted);
  }

  Future<void> quit({bool keep = true}) async {
    if (_closing) return;
    _closing = true;
    // The core answers states within a second, or not at all.
    if (keep && playing) await Native.saveState(_state(_exit).path).timeout(const Duration(seconds: 4), onTimeout: () => false);
    _stage?.cancel();
    if (language != null) Native.stop();
    exit(0);
  }

  void _setActive(bool on) {
    if (on == _active) return;
    _active = on;
    if (playing && !_busy && !on) {
      // It may be closed from here on without saying so.
      _busy = true;
      Native.saveState(_state(_exit).path).whenComplete(() {
        _busy = false;
        Native.pause(!_active || _stopped);
      });
    } else {
      Native.pause(!on || _stopped);
    }
    _keys.clear();
    _update();
  }

  // ---- the ROM ----

  /// Beside the app, where things are downloaded and where emulators keep them.
  List<String> _romFolders() {
    final app = Platform.environment['APPIMAGE'];
    final home = places.home;
    final cards = [
      for (final base in ['/run/media', '/run/media/${Platform.environment['USER'] ?? 'deck'}'])
        if (Directory(base).existsSync())
          for (final d in _dirs(base)) ...[d, '$d/Emulation/roms/snes', '$d/Emulation/roms/sfc'],
    ];
    return [
      '${places.inside}/game',
      if (app != null) File(app).parent.path,
      '$home/Downloads', '$home/Descargas', '$home/Desktop', '$home/Escritorio', '$home/Documents', '$home/Documentos',
      '$home/Emulation/roms/snes', '$home/Emulation/roms/sfc', '$home/ROMs/snes', '$home/Games',
      ...cards,
    ];
  }

  static List<String> _dirs(String path) {
    try {
      return [for (final d in Directory(path).listSync()) if (FileSystemEntity.isDirectorySync(d.path)) d.path]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } on FileSystemException {
      return const [];
    }
  }

  static List<File> _files(String path, RegExp kind) {
    try {
      return [for (final f in Directory(path).listSync()) if (kind.hasMatch(f.path) && FileSystemEntity.isFileSync(f.path)) File(f.path)]
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    } on FileSystemException {
      return const [];
    }
  }

  static final _romKind = RegExp(r'\.(sfc|smc|zip)$', caseSensitive: false);

  Future<void> _lookForRom() async {
    waiting = 'home_searching'.tr;
    notifyListeners();
    for (final folder in _romFolders()) {
      final named = RegExp('rudra|rudora|rnh|hihou', caseSensitive: false);
      for (final file in _files(folder, _romKind)) {
        if (!named.hasMatch(file.path.split('/').last) && !folder.endsWith('/game')) continue;
        if (await _takeRom(file)) return;
      }
    }
    waiting = '';
  }

  Future<bool> _takeRom(File file) async {
    final into = places.roms, patches = '${places.inside}/patches', path = file.path;
    if (!await _prepare(path, patches, into)) return false;
    _findVersions();
    return ready.isNotEmpty;
  }

  /// Static: what goes to the other isolate must not take the game with it.
  static Future<bool> _prepare(String path, String patches, String into) => Isolate.run(() {
        try {
          final rom = Roms.read(File(path));
          if (rom == null) return false;
          Roms.prepare(rom, patches, Directory(into));
          return true;
        } on FileSystemException {
          return false;
        }
      });

  void _askRom() {
    waiting = '';
    if (menus.isOpen) return;
    menus.open(MenuPage('pc_rom_title'.tr, hint: () => 'pc_rom_hint'.tr, () => [
          Item('pc_browse'.tr, () => _browse(places.home, _romKind, _romPicked)),
          Item('emu_menu_quit'.tr, () => quit()),
        ]));
  }

  Future<void> _romPicked(File file) async {
    if (!await _takeRom(file)) return tell('pc_rom_wrong'.tr);
    menus.closeAll();
    _start(Language.of(store.find<String>('language')) ?? _usual);
  }

  /// Folders and files as pages of the menu.
  void _browse(String path, RegExp kind, void Function(File) picked, {bool first = true}) {
    final name = path == '/' ? '/' : path.split('/').last;
    final rows = <Item>[
      if (first && path != '/') ...[
        if (Directory('/run/media').existsSync()) Item('pc_cards'.tr, () => _browse('/run/media', kind, picked, first: false)),
        for (final d in ['Downloads', 'Descargas'])
          if (Directory('$path/$d').existsSync()) Item('$d/', () => _browse('$path/$d', kind, picked, first: false)),
      ],
      for (final f in _files(path, kind)) Item(f.path.split('/').last, () => picked(f)),
      for (final d in _dirs(path))
        if (!d.split('/').last.startsWith('.')) Item('${d.split('/').last}/', () => _browse(d, kind, picked, first: false)),
    ];
    menus.open(MenuPage(name, () => rows.isEmpty ? [Item('pc_folder_empty'.tr, menus.back)] : rows));
  }

  // ---- picture ----

  void _wide() => Native.wideMaps(store.get('wide', true));
  bool get wide => store.get('wide', true);
  String get filter => store.get('filter', firstFilter);

  void _filter() {
    Native.filter(filter.isEmpty || !Native.hasFilters ? '' : '${places.inside}/shaders/$filter');
    final (w, h) = _size;
    if (w > 0) Native.show(w, h);
  }

  /// Pixels it takes on the screen.
  void showAt(int w, int h) {
    if (_size == (w, h)) return;
    _size = (w, h);
    Native.show(w, h);
  }

  void _colors() => Native.windowColors(store.get('inside', -1), store.get('letters', -1));

  // ---- what is played with ----

  void applyComforts() {
    bool on(Comfort c) => c.on(store);
    final text = store.get('text', 0);
    Native.comforts(
      battle: on(Comfort.autoBattle), items: on(Comfort.moreItems), saves: on(Comfort.autosave), run: on(Comfort.run),
      text: text, towns: on(Comfort.townMap), mantras: on(Comfort.moreMantras),
    );
    final chosen = store.list('cheats');
    Native.cheats([for (final c in _cheats) if (chosen.contains(c.id)) ...c.codes, if (text > 0) ...Cheat.fastText]);
  }

  void setComfort(Comfort c, bool on) {
    store.set(c.code, on);
    applyComforts();
    notifyListeners();
  }

  int get speed => store.get('speed', 1).clamp(1, mostSpeed);

  void _fast() {
    final held = place == Place.game && _held.contains(Act.fast) && !_ignored.contains(Act.fast);
    final fixed = atTitle ? 1 : speed, next = held ? (fixed + 1).clamp(1, mostSpeed) : fixed;
    if (next != _speed) Native.speed(_speed = next);
  }

  void _nextSpeed() {
    store.set('speed', speed % mostSpeed + 1);
    _fast();
  }

  void _setLocale() {
    final chosen = store.get('menus', '');
    final played = switch (language) { Language.es => 'es_ES', Language.ja => 'ja_JP', Language.en => 'en_US', null => null };
    Get.updateLocale(chosen.isEmpty ? played == null ? AppLocales.resolve(ui.PlatformDispatcher.instance.locale) : AppLocales.fromTag(played) : AppLocales.fromTag(chosen));
  }

  // ---- buttons ----

  static final _keyboardKeys = {
    LogicalKeyboardKey.arrowUp: Act.up, LogicalKeyboardKey.arrowDown: Act.down, LogicalKeyboardKey.arrowLeft: Act.left,
    LogicalKeyboardKey.arrowRight: Act.right, LogicalKeyboardKey.keyX: Act.a, LogicalKeyboardKey.keyZ: Act.b,
    LogicalKeyboardKey.keyS: Act.x, LogicalKeyboardKey.keyA: Act.y, LogicalKeyboardKey.keyQ: Act.l, LogicalKeyboardKey.keyW: Act.r,
    LogicalKeyboardKey.enter: Act.start, LogicalKeyboardKey.shiftLeft: Act.select, LogicalKeyboardKey.shiftRight: Act.select,
    LogicalKeyboardKey.tab: Act.panel, LogicalKeyboardKey.escape: Act.pause, LogicalKeyboardKey.space: Act.fast,
    LogicalKeyboardKey.backspace: Act.rewind,
  };

  KeyEventResult _key(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.f11) {
      if (event is KeyDownEvent) window.invokeMethod<void>('fullscreen').ignore();
      return KeyEventResult.handled;
    }
    final act = _keyboardKeys[key];
    if (event is KeyUpEvent) _keys.remove(key);
    if (Steer.writing && place == Place.panel && act != Act.pause && act != Act.up && act != Act.down) {
      if (event is KeyUpEvent) _update();
      return KeyEventResult.ignored;
    }
    if (act == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _keys.add(key);
    if (event is! KeyRepeatEvent) _update();
    return KeyEventResult.handled;
  }

  void _padChanged(int bits) {
    if (bits < 0) return;
    if (_capture != null && _active) return _capturing(bits);
    _bits = bits;
    _update();
  }

  void _update() {
    final now = _active ? {..._pad.held(_bits), for (final k in _keys) _keyboardKeys[k]!} : <Act>{};
    _look = _active
        ? Offset((_bits & PadKey.lookRight != 0 ? 1 : 0) - (_bits & PadKey.lookLeft != 0 ? 1.0 : 0), (_bits & PadKey.lookDown != 0 ? 1 : 0) - (_bits & PadKey.lookUp != 0 ? 1.0 : 0))
        : Offset.zero;
    final pressed = now.difference(_held);
    _held = now;
    _ignored = _ignored.intersection(now);
    for (final act in pressed) {
      _press(act);
    }
    _again.now(place == Place.game || place == Place.panel && steer.pad.steer != null ? const {} : now.difference(_ignored));
    _send();
  }

  Place _was = Place.game;

  /// A button that closed or opened something does nothing else until it is released.
  void _place() {
    final now = place;
    if (now != _was) {
      if (now == Place.game || _was == Place.game) _ignored = Set.of(_held);
      _was = now;
      if (now != Place.panel) _again.stop();
    }
    _send();
  }

  void _send() {
    final play = place == Place.game && playing && _active ? _held.difference(_ignored) : const <Act>{};
    final mask = play.fold(0, (m, a) => m | a.bit);
    if (mask != _sent) Native.buttons(_sent = mask);
    final back = play.contains(Act.rewind);
    if (back != _rewinding) Native.rewind(_rewinding = back);
    _fast();
  }

  void _say(Act act) => _press(act);

  void _press(Act act) {
    switch (place) {
      case Place.tale:
        tale.press(act);
      case Place.menus:
        if (_capture == null) menus.press(act);
      case Place.title:
        _titlePress(act);
      case Place.panel:
        if (act == Act.panel || act == Act.pause) return showPanel(false);
        steer.press(act);
      case Place.game:
        switch (act) {
          case Act.panel:
            showPanel(true);
          case Act.pause:
            openMenu();
          case Act.saves:
            _openSaves();
          case Act.speed:
            _nextSpeed();
            tell('${'emu_menu_speed'.tr}: X$speed');
          default:
        }
    }
  }

  int _frames = 0;

  /// Each frame, with the panel on sight.
  void frame() {
    if (place != Place.panel) return;
    if (++_frames % 30 == 0) steer.keep();
    if (_look != Offset.zero) steer.look(_look);
    if (steer.pad.steer case final move?) {
      Offset way = Offset.zero;
      if (_held.contains(Act.up)) way += const Offset(0, -1);
      if (_held.contains(Act.down)) way += const Offset(0, 1);
      if (_held.contains(Act.left)) way += const Offset(-1, 0);
      if (_held.contains(Act.right)) way += const Offset(1, 0);
      if (way != Offset.zero) move(way * 7);
    }
  }

  Future<void> _keyboard() async {
    if (!await Shell.keyboard()) tell('pc_write_hint'.tr);
  }

  // ---- the panel ----

  /// In per cent. The screen of a Deck is small.
  int get panelSize => store.get('panelSize', 130);

  bool get slide => !store.get('plain', false);

  void showPanel(bool on) {
    if (on == panel || on && (!playing || _busy)) return;
    if (!on) {
      FocusManager.instance.primaryFocus?.unfocus();
      navigator.currentState?.popUntil((r) => r.isFirst);
    }
    panel = on;
    _place();
    notifyListeners();
    if (on) Future<void>.delayed(const Duration(milliseconds: 250), () => panel ? steer.first() : null);
  }

  void tell(String message) {
    note = message;
    _note?.cancel();
    _note = Timer(const Duration(milliseconds: 2600), () {
      note = '';
      notifyListeners();
    });
    notifyListeners();
  }

  // ---- title ----

  List<(String, VoidCallback)> get titleOptions => [
        if (_canGoOn) ('emu_start_continue'.tr, () => _goOnFrom(_exit)),
        ('emu_start_new'.tr, _leaveTitle),
        if (_saved.isNotEmpty || _hasSave) ('emu_start_load'.tr, _openLoad),
        ('emu_menu_options'.tr, _openOptions),
        ('emu_menu_quit'.tr, () => quit(keep: false)),
      ];
  List<Language> get languages => [for (final l in const [Language.en, Language.es, Language.ja]) if (ready.contains(l)) l];

  void _titlePress(Act act) {
    final n = titleOptions.length, all = n + languages.length;
    switch (act) {
      case Act.left:
        titleAt = titleAt < n ? (titleAt - 1) % n : n + (titleAt - n - 1) % languages.length;
      case Act.right:
        titleAt = titleAt < n ? (titleAt + 1) % n : n + (titleAt - n + 1) % languages.length;
      case Act.up when titleAt < n && languages.length > 1:
        titleAt = (n + languages.indexOf(language!)).clamp(0, all - 1);
      case Act.down when titleAt >= n:
        titleAt = 0;
      case Act.a || Act.start:
        return pickTitle(titleAt);
      default:
    }
    notifyListeners();
  }

  void pickTitle(int at) {
    final options = titleOptions;
    titleAt = at;
    if (at < options.length) return options[at].$2();
    final wanted = languages[at - options.length];
    if (wanted == language) return;
    store.set('language', wanted.name);
    _restart(wanted);
  }

  bool _asked = false;

  void _tick() {
    if (language == null || _closing) return;
    final [now, progress, _] = Native.stage();
    final before = (covered, waiting, song);
    if (atTitle) {
      final done = progress < 0 && now >= 0;
      waiting = done || progress < 0 ? '' : '${'emu_start_waiting'.tr}  $progress %';
      covered = !done || DateTime.now().difference(_opened) < const Duration(seconds: 3);
      song = '';
    } else {
      song = now >= 0 ? 'emu_music_note'.tr : '';
      // The panel comes by itself, once, when it has something to ask (RudraKeepDialog).
      if (!Native.asks) {
        _asked = false;
      } else if (!_asked && _active && place == Place.game && !_busy) {
        _asked = true;
        showPanel(true);
      }
    }
    Native.hush(atTitle && covered);
    if (Native.stats().first == -1 && waiting != 'emu_load_failed'.tr) waiting = 'emu_load_failed'.tr;
    if (before != (covered, waiting, song)) notifyListeners();
  }

  void _leaveTitle() {
    if (!atTitle) return;
    menus.closeAll();
    atTitle = covered = false;
    playing = true;
    Native.hush(false);
    Native.playGame();
    Native.pause(!_active);
    _changed();
    _tutorial = Timer(const Duration(milliseconds: 900), _showTutorial);
  }

  bool get _canGoOn {
    final last = _state(_exit), then = File('${last.path}.sram');
    if (!last.existsSync() || !then.existsSync()) return false;
    if (!_save.existsSync()) return true;
    final a = _save.readAsBytesSync(), b = then.readAsBytesSync();
    return a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
  }

  void _goOnFrom(int slot) {
    _leaveTitle();
    _saveOrLoad(false, slot);
    var tries = 20;
    _recap = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (!playing || !Comfort.recap.on(store)) return t.cancel();
      if (place != Place.game || _busy || !_active) return;
      final journal = Native.journal(-1);
      final rest = _restOf(journal);
      if (rest == null) {
        if (--tries < 0) t.cancel();
        return;
      }
      t.cancel();
      if (rest >= 24 * 3600) _openRecap(journal);
    });
  }

  // ---- states ----

  List<int> get _saved => [for (var i = 0; i <= _exit; i++) if (_state(i).existsSync()) i];
  bool get _hasSave => _save.existsSync() && SaveFile.problem(_save.readAsBytesSync()) == null;

  String _slotName(int slot) => slot < slots
      ? '${'emu_menu_slot'.tr} ${slot + 1}'
      : slot < _exit
          ? '${'emu_menu_auto'.tr} ${slot - slots + 1}'
          : 'emu_menu_last'.tr;

  static String day(DateTime t) {
    String two(int n) => '$n'.padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  Future<ui.Image?> _picture(int slot) async {
    final file = File('${_state(slot).path}.pic');
    const w = 256, h = 224;
    if (!file.existsSync() || file.lengthSync() != w * h * 2) return null;
    final from = file.readAsBytesSync(), out = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      final p = from[i * 2] | from[i * 2 + 1] << 8, r = p >> 11, g = p >> 5 & 63, b = p & 31;
      out[i * 4] = r << 3 | r >> 2;
      out[i * 4 + 1] = g << 2 | g >> 4;
      out[i * 4 + 2] = b << 3 | b >> 2;
      out[i * 4 + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(out, w, h, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  Future<List<Item>> _rows(List<int> which, void Function(int) pick) async => [
        for (final slot in which)
          Item(_slotName(slot), () => pick(slot),
              note: _state(slot).existsSync() ? day(_state(slot).lastModifiedSync()) : 'emu_menu_empty'.tr, picture: await _picture(slot)),
      ];

  Future<void> _openLoad() async {
    final rows = await _rows(_saved, _goOnFrom);
    if (_hasSave) rows.add(Item('emu_load_own'.tr, _leaveTitle));
    menus.open(MenuPage('emu_start_load'.tr, hint: () => 'emu_load_which'.tr, () => rows));
  }

  void _openSaves() {
    if (!playing || _busy) return;
    _stop();
    menus.open(MenuPage('emu_saves_title'.tr, () => [
          Item('emu_menu_save'.tr, () => _openSlots(true)),
          Item('emu_menu_load'.tr, () => _openSlots(false)),
        ]));
  }

  Future<void> _openSlots(bool save) async {
    final which = save ? [for (var i = 0; i < slots; i++) i] : _saved;
    final rows = await _rows(which, (slot) {
      if (!save || !_state(slot).existsSync()) {
        _saveOrLoad(save, slot);
        return;
      }
      menus.open(MenuPage('${'emu_replace_title'.tr} ${_slotName(slot)}', () => [
            Item('emu_replace_yes'.tr, () => _saveOrLoad(true, slot)),
            Item('emu_replace_no'.tr, menus.back),
          ]));
    });
    menus.open(MenuPage(save ? 'emu_menu_save'.tr : 'emu_menu_load'.tr,
        hint: () => save ? 'emu_save_hint'.tr : rows.isEmpty ? 'emu_load_none'.tr : 'emu_load_hint'.tr, () => rows));
  }

  Future<void> _saveOrLoad(bool save, int slot) async {
    if (_busy) return;
    _busy = true;
    final path = _state(slot).path;
    final ok = await (save ? Native.saveState(path) : Native.loadState(path));
    _busy = false;
    tell(ok
        ? '${save ? 'emu_state_saved'.tr : 'emu_state_loaded'.tr} · ${_slotName(slot)}'
        : save ? 'emu_state_save_failed'.tr : 'emu_state_load_failed'.tr);
    if (ok && _stopped) _goOn();
  }

  // ---- pause ----

  void _stop() {
    _stopped = true;
    Native.pause(true);
  }

  void _goOn() {
    _stopped = false;
    menus.closeAll();
    Native.pause(!_active);
    _place();
  }

  void _menusLeft() {
    if (ready.isEmpty) {
      Future.microtask(_askRom);
    } else if (_stopped) {
      _goOn();
    }
  }

  void openMenu() {
    if (!playing || _busy) return;
    _stop();
    menus.open(MenuPage('emu_menu_title'.tr, () => [
          Item('emu_menu_resume'.tr, _goOn),
          Item('emu_saves_title'.tr, _openSaves),
          Item('${'emu_menu_speed'.tr}: X$speed', _nextSpeed),
          Item('emu_menu_options'.tr, _openOptions),
          Item('emu_menu_guide'.tr.split('\n').first, () => _visit('https://gamefaqs.gamespot.com/snes/564407-rudra-no-hihou/faqs/52802')),
          Item('emu_menu_reset'.tr, () async {
            if (!await Native.reset()) tell('emu_reset_failed'.tr);
            _goOn();
          }),
          Item('emu_menu_exit'.tr, () => _askToLeave(() async => _restart(language!))),
          Item('emu_menu_quit'.tr, () => _askToLeave(() => quit(keep: false))),
        ]));
  }

  void _askToLeave(Future<void> Function() leave) => menus.open(MenuPage('emu_quit_title'.tr, hint: () => 'emu_quit_message'.tr, () => [
        Item('emu_quit_save'.tr, () async {
          if (_busy) return;
          _busy = true;
          final ok = await Native.saveState(_state(_exit).path);
          _busy = false;
          if (!ok) return tell('emu_state_save_failed'.tr);
          await leave();
        }),
        Item('emu_quit_lose'.tr, leave),
        Item('emu_quit_cancel'.tr, menus.back),
      ]));

  Future<void> _visit(String url) async {
    if (!await Shell.open(url)) tell('emu_guide_failed'.tr);
  }

  // ---- options ----

  void _openOptions() => menus.open(MenuPage('emu_menu_options'.tr, () => [
        Item('emu_menu_picture'.tr, _openPictures),
        Item('emu_colors_title'.tr, _openColors),
        Item('emu_menu_controls'.tr, _openControls),
        Item('emu_menu_comforts'.tr, _openComforts),
        Item('emu_menu_cheats'.tr, _openCheats),
        Item('emu_menu_savefile'.tr, _openSaveFile),
        Item('pc_menu_language'.tr, _openLanguages),
        Item('emu_tutorial_again'.tr, () => tale.open('emu_tutorial_title'.tr, [for (final p in _tutorialPages()) p.$2],
            ticked: _tutorialTicked, tick: _tickTutorial, closed: () {})),
        Item('emu_update_title'.tr + (newer == null ? '' : ' · ${newer!.version}'), _openUpdates),
        Item('about'.tr, _openAbout),
      ]));

  void _openPictures() {
    const groups = {'pixel': 'emu_picture_pixel', 'crt': 'emu_picture_crt', 'smooth': 'emu_picture_smooth', 'lcd': 'emu_picture_lcd'};
    void shape(bool on) {
      store.set('wide', on);
      _wide();
      notifyListeners();
    }

    menus.open(MenuPage('emu_menu_picture'.tr, hint: () => 'emu_picture_hint'.tr, () => [
          Item('emu_picture_square'.tr, () => shape(false), checked: !wide),
          Item('emu_picture_wide'.tr, () => shape(true), checked: wide),
          for (final (kind, name, file) in filters)
            if (file.isEmpty || Native.hasFilters)
              Item(
                  switch (kind) {
                    'none' => 'emu_picture_none'.tr,
                    'light' => 'emu_picture_light'.tr,
                    _ => '${groups[kind]!.tr} · $name',
                  }, () {
                store.set('filter', file);
                _filter();
                notifyListeners();
              }, checked: filter == file),
        ]));
  }

  void _openColors() {
    int inside() => store.get('inside', -1);
    int letters() => store.get('letters', -1);
    int seen(int chosen, List<(String, int)> all) => chosen < 0 ? all.first.$2 : chosen;
    void choose(String title, String key, List<(String, int)> all) => menus.open(MenuPage(title, () => [
          for (final (i, (name, color)) in all.indexed)
            Item(name.tr, () {
              store.set(key, i == 0 ? -1 : color);
              _colors();
            },
                checked: seen(store.get(key, -1), all) == color,
                sample: key == 'inside' ? (color, seen(letters(), letterColors)) : (seen(inside(), insideColors), color)),
        ]));
    String name(int chosen, List<(String, int)> all) => all.firstWhere((c) => c.$2 == seen(chosen, all), orElse: () => all.first).$1.tr;
    menus.open(MenuPage('emu_colors_title'.tr, hint: () => 'emu_colors_hint'.tr, () => [
          Item('${'emu_colors_inside'.tr}: ${name(inside(), insideColors)}', () => choose('emu_colors_inside'.tr, 'inside', insideColors)),
          Item('${'emu_colors_letters'.tr}: ${name(letters(), letterColors)}', () => choose('emu_colors_letters'.tr, 'letters', letterColors)),
        ]));
  }

  void _openComforts() => menus.open(MenuPage('emu_menu_comforts'.tr, hint: () => 'emu_comforts_hint'.tr, () => [
        Item('${'emu_text_speed'.tr}: ${textSpeeds[store.get('text', 0)].tr}', () {
          menus.open(MenuPage('emu_text_speed'.tr, hint: () => 'emu_text_hint'.tr, () => [
                for (final (i, name) in textSpeeds.indexed)
                  Item(name.tr, () {
                    store.set('text', i);
                    applyComforts();
                  }, checked: store.get('text', 0) == i),
              ]));
        }),
        for (final c in Comfort.values) Item(c.label.tr, () => setComfort(c, !c.on(store)), checked: c.on(store)),
        Item('panel_size'.trParams({'n': '$panelSize'}), () {
          store.set('panelSize', panelSize >= 160 ? 90 : panelSize + 10);
          notifyListeners();
        }),
        Item('emu_plain_swap'.tr, () => store.set('plain', slide), checked: !slide),
      ]));

  void _openCheats() => menus.open(MenuPage('emu_menu_cheats'.tr, hint: () => 'emu_cheats_hint'.tr, () {
        final on = store.list('cheats');
        return [
          for (final c in _cheats)
            Item(c.name['emu_lang'.tr] ?? c.name['en']!, () {
              store.set('cheats', on.contains(c.id) ? ([...on]..remove(c.id)) : [...on, c.id]);
              applyComforts();
            }, checked: on.contains(c.id)),
        ];
      }));

  void _openLanguages() => menus.open(MenuPage('pc_menu_language'.tr, () => [
        Item('pc_language_game'.tr, () => _setMenus(''), checked: store.get('menus', '').isEmpty),
        for (final l in AppLocales.supported)
          Item(AppLocales.nameKeys[AppLocales.tagOf(l)]!.tr, () => _setMenus(AppLocales.tagOf(l)), checked: store.get('menus', '') == AppLocales.tagOf(l)),
      ]));

  void _setMenus(String tag) {
    store.set('menus', tag.isEmpty ? null : tag);
    _setLocale();
  }

  void _openAbout() => menus.open(MenuPage('about'.tr, hint: () => '${'about_port'.tr}  ${'about_based'.tr}\n${'about_version'.trParams({'version': version})}', () {
        Item link(String title, String who, String url) => Item(title, () => _visit(url), note: who);
        return [
          link('about_port'.tr, 'GitHub: EstebanTet/El-tesoro-de-los-Rudras', Snes.portUrl),
          link('about_translation'.tr, 'about_translation_desc'.tr, Snes.translationUrl),
          link('about_english'.tr, 'about_english_desc'.tr, Snes.englishUrl),
          link('DSnes', 'about_authors'.tr, Snes.repoUrl),
          for (final (name, author, url) in Snes.credits)
            if (name != 'rcheevos') link(name, author, url),
        ];
      }));

  // ---- buttons of one's own ----

  Act? _capture;
  int _most = 0;
  Timer? _patience;

  void _openControls() => menus.open(MenuPage('emu_menu_controls'.tr, hint: () => 'pc_controls_hint'.tr, () => [
        for (final act in Act.values)
          if (act.isPort) Item(act.label.tr, () => _ask(act), note: _keysOf(act)),
        Item('pc_by_letter'.tr, () => _byPlace(false), checked: map.keys[Act.a] == PadKey.a && map.keys[Act.b] == PadKey.b),
        Item('pc_by_place'.tr, () => _byPlace(true), checked: map.byPlace),
        for (final act in const [Act.a, Act.b, Act.x, Act.y, Act.l, Act.r, Act.start, Act.select])
          Item('Super Nintendo: ${act.name.length == 1 ? act.name.toUpperCase() : act.name.capitalizeFirst}', () => _ask(act), note: _keysOf(act)),
        Item('pc_restore'.tr, () {
          map.keys
            ..clear()
            ..addAll(PadMap.usual);
          _keepPad();
        }),
      ]));

  String _keysOf(Act act) => switch (map.keys[act] ?? 0) { 0 => 'pc_no_button'.tr, final mask => PadKey.name(mask) };

  void _byPlace(bool on) {
    map.setByPlace(on);
    _keepPad();
  }

  void _keepPad() => store.set('pad', map.toJson());

  void _ask(Act act) {
    _capture = act;
    _most = 0;
    final name = act.isPort ? act.label.tr : act.name.length == 1 ? act.name.toUpperCase() : act.name.capitalizeFirst!;
    menus.open(MenuPage(name, hint: () => _most == 0 ? 'pc_press'.tr : PadKey.name(_most), () => const []));
    _patience?.cancel();
    _patience = Timer(const Duration(seconds: 6), () {
      if (_most != 0) return;
      // Nothing pressed: without a button, except for what is needed to get out of here.
      if (act.isPort && act != Act.pause) map.keys[act] = 0;
      _captured();
    });
  }

  /// All the buttons that were held at once, when the last one is released.
  void _capturing(int bits) {
    final fresh = bits & ~_bits;  // the one that opened this page is still held
    _bits &= bits;
    if (fresh & ~PadKey.directions != 0) {
      _most |= fresh & ~PadKey.directions;
      menus.update();
    } else if (_most != 0 && bits & ~PadKey.directions == 0) {
      map.assign(_capture!, _most);
      _captured();
    }
  }

  void _captured() {
    _patience?.cancel();
    _capture = null;
    _keepPad();
    menus.back();
  }

  // ---- saves in and out ----

  void _openSaveFile() => menus.open(MenuPage('emu_menu_savefile'.tr, hint: () => 'emu_savefile_hint'.tr, () => [
        Item('emu_savefile_import'.tr, () => _browse(places.home, RegExp(r'\.(rudras|srm|sav)$', caseSensitive: false), _import)),
        Item('emu_backup_export'.tr, () => _export('Rudras-${DateTime.now().toIso8601String().substring(0, 10)}.rudras',
            () => Backup.make(places, version: version, language: language))),
        Item('emu_savefile_export'.tr, () {
          if (!_hasSave) return tell('emu_savefile_none'.tr);
          _export('$_name.srm', _save.readAsBytesSync);
        }),
      ]));

  void _export(String name, Uint8List Function() make) {
    final folder = [for (final d in ['Downloads', 'Descargas', '.']) '${places.home}/$d'].firstWhere((d) => Directory(d).existsSync());
    try {
      SaveFile.write('$folder/$name', make());
      tell('${'emu_savefile_exported'.tr} ${folder.endsWith('.') ? places.home : folder}/$name');
    } on FileSystemException {
      tell('emu_savefile_failed'.tr);
    }
  }

  void _import(File file) {
    final Uint8List bytes;
    try {
      if (file.lengthSync() > 128 * 1024 * 1024) return tell('emu_savefile_wrong'.tr);
      bytes = file.readAsBytesSync();
    } on FileSystemException {
      return tell('emu_savefile_failed'.tr);
    }
    if (Backup.isOne(bytes)) return _importCopy(bytes);
    final save = SaveFile.of(bytes), wrong = SaveFile.problem(save);
    if (wrong != null) return tell(wrong.tr);
    menus.open(MenuPage('emu_savefile_replace'.tr, hint: () => 'emu_savefile_replace_hint'.tr, () => [
          Item('emu_savefile_yes'.tr, () => _restart(language!, () => SaveFile.replace(_save.path, save))),
          Item('emu_savefile_no'.tr, menus.back),
        ]));
  }

  void _importCopy(Uint8List bytes) {
    if (bytes[8] != 0) return tell('emu_backup_password'.tr);
    final Map<String, Uint8List> files;
    try {
      files = Backup.open(bytes);
    } on FormatException {
      return tell('emu_savefile_wrong'.tr);
    }
    final when = Backup.made(files), played = Backup.language(files);
    menus.open(MenuPage('emu_backup_title'.tr, hint: () => [if (when != null) day(when), ?played?.label, 'pc_backup_hint'.tr].join(' · '), () => [
          Item('emu_backup_yes'.tr, () {
            if (played != null) store.set('language', played.name);
            _restart(played ?? language!, () {
              try {
                Backup.restore(places, files);
              } on FileSystemException {
                tell('emu_savefile_failed'.tr);
              }
            });
          }),
          Item('emu_savefile_no'.tr, menus.back),
        ]));
  }

  // ---- updates ----

  Future<Release?> _lookForUpdate() async {
    try {
      final found = await Release.look('emu_lang'.tr);
      newer = found != null && Release.newer(found.version, version) ? found : null;
      notifyListeners();
      return newer;
    } on Object {
      return Future.error('no answer');
    }
  }

  void _openUpdates() {
    var news = '';
    menus.open(MenuPage('emu_update_title'.tr, hint: () => news.isNotEmpty ? news : newer != null ? '${'emu_update_news'.tr} ${newer!.version}: ${newer!.news}' : 'pc_update_hint'.tr, () => [
          if (newer case final n?) Item('${'pc_update_get'.tr} ${n.version}', () => _visit(n.page)),
          Item('emu_update_look'.tr, () async {
            news = 'emu_update_looking'.tr;
            menus.update();
            try {
              news = await _lookForUpdate() == null ? '${'emu_update_latest'.tr} ($version)' : '';
            } on Object {
              news = 'emu_cloud_no_answer'.tr;
            }
            menus.update();
          }),
          Item('emu_update_auto'.tr, () => store.set('updates', !store.get('updates', true)), checked: store.get('updates', true)),
        ]));
  }

  // ---- boxes over the game ----

  List<(String, List<InlineSpan>)> _tutorialPages() {
    String keys(Act act) => _keysOf(act);
    String where(List<Act> acts) => [
          for (final key in {for (final act in acts) ...PadKey.where(map.keys[act] ?? 0)}) '\n${key.tr}',
        ].join();
    return [
      for (final (name, text) in [
        ('panel', 'pc_tutorial_panel'.trParams({'panel': keys(Act.panel)}) + where([Act.panel])),
        ('pause', 'pc_tutorial_pause'.trParams({'pause': keys(Act.pause), 'fast': keys(Act.fast), 'rewind': keys(Act.rewind)}) +
              where([Act.pause, Act.fast, Act.rewind])),
        ('write', 'pc_tutorial_write'.tr),
        ('copy', 'pc_tutorial_copy'.tr),
      ])
        (name, [TextSpan(text: text)]),
    ];
  }

  bool _tutorialTicked() => _tutorialPages().every((p) => store.list('tutorial').contains(p.$1));
  void _tickTutorial(bool on) => store.set('tutorial', on ? [for (final p in _tutorialPages()) p.$1] : const <String>[]);

  void _showTutorial() {
    if (!playing || _closing) return;
    if (place != Place.game || _busy || !_active) {
      _tutorial = Timer(const Duration(milliseconds: 500), _showTutorial);
      return;
    }
    final known = store.list('tutorial'), pages = [for (final p in _tutorialPages()) if (!known.contains(p.$1)) p.$2];
    if (pages.isEmpty) return;
    _stop();
    tale.open('emu_tutorial_title'.tr, pages, ticked: _tutorialTicked, tick: _tickTutorial, closed: _goOn);
  }

  static List<List<String>> _lines(String journal) => [for (final l in journal.split('\n')) l.split('\t')];

  /// Seconds without playing; null while the notebook does not know.
  static int? _restOf(String journal) {
    final about = _lines(journal).where((l) => l[0] == 'a' && l.length == 5).firstOrNull;
    final rest = about == null ? null : int.tryParse(about[3]);
    return rest == null || rest < 0 ? null : rest;
  }

  /// The paragraphs of Recap.kt.
  void _openRecap(String journal) {
    final lines = _lines(journal);
    List<List<String>> of(String kind, int size) => [for (final l in lines) if (l[0] == kind && l.length == size) l];
    final about = of('a', 5).first, where = of('w', 4).firstOrNull;
    final here = where?[1] == '1' ? [for (final p in where!.skip(2)) if (p.isNotEmpty) p].join(' · ') : 'emu_recap_world'.tr;
    final before = [for (final l in of('v', 2)) if (l[1].isNotEmpty) l[1]], beasts = int.tryParse(about[4]) ?? 0;
    final done = [
      if (beasts > 0) 'emu_recap_beasts'.tr.replaceAll('@n', '$beasts'),
      for (final l in of('u', 3)) 'emu_recap_level'.tr.replaceAll('@who', l[1]).replaceAll('@n', l[2]),
    ];
    final paragraphs = [
      ('', [if (about[1].isNotEmpty) 'emu_recap_story'.tr.replaceAll('@n', about[1]), 'emu_recap_days'.tr.replaceAll('@n', about[2])].join(' · ')),
      if (here.isNotEmpty) ('emu_recap_here', here),
      if (before.isNotEmpty) ('emu_recap_before', before.join(' → ')),
      if (of('q', 3).isNotEmpty) ('emu_recap_said', [for (final l in of('q', 3)) '\n${l[1].isEmpty ? '' : '${l[1]}: '}${l[2]}'].join()),
      if (done.isNotEmpty) ('emu_recap_done', done.join(' · ')),
    ];
    _stop();
    tale.open(
      'emu_recap_title'.tr,
      [
        [
          for (final (i, (heading, text)) in paragraphs.indexed) ...[
            if (i > 0) const TextSpan(text: '\n'),
            if (heading.isNotEmpty) TextSpan(text: '${heading.tr}: ', style: const TextStyle(color: Snes.gold)),
            TextSpan(text: text),
          ],
        ],
      ],
      ticked: () => !Comfort.recap.on(store),
      tick: (on) => setComfort(Comfort.recap, !on),
      closed: _goOn,
    );
  }

  // ---- what the panel asks for ----

  Map<String, Answer> get answers => {
        'com.sebappz.dsnes/emu': _emu,
        'com.sebappz.dsnes/bottom': (_) async => null,
      };

  Future<Object?> _emu(MethodCall call) async {
    final all = call.arguments is Map ? call.arguments as Map : const {};
    T of<T>(String key, T usual) => switch (all[key]) { final T v => v, _ => usual };
    void comfort(Comfort c) => setComfort(c, of('on', c.usual));
    switch (call.method) {
      case 'status':
        final state = language == null ? 0 : Native.state;
        return {'state': state, 'gameName': state == 0 ? null : _name, 'crc32': state == 0 ? null : crc};
      case 'readWram':
        return Native.readWram(of('offset', 0), of('length', 0));
      case 'playSong':
        return Native.playSong(of('song', -1));
      case 'map':
        return Native.map(of('version', 0), of('area', false));
      case 'battle':
        final text = Native.battle();
        if (text.isEmpty) return text;
        return [
          text,
          if (!Comfort.enemyNumbers.on(store)) 'n\n',
          if (!Comfort.enemyLife.on(store)) 'v\n',
          if (!Comfort.enemyWeakness.on(store)) 'w\n',
        ].join();
      case 'journal':
        return Native.journal(of('version', 0));
      case 'travel':
        showPanel(false);  // first: changing screens drops what was being done
        Native.travel(of('area', false), of('x', 0), of('y', 0));
        return null;
      case 'wear' || 'cast':
        return Native.menu(call.method == 'wear', of('a', 0), of('b', 0), of('c', 0));
      case 'hand':
        Native.hand(of('phase', 0), of('row', 0), of('page', 0));
        return null;
      case 'autoBattle':
        comfort(Comfort.autoBattle);
        return null;
      case 'enemyNumbers':
        comfort(Comfort.enemyNumbers);
        return null;
      case 'enemyLife':
        comfort(Comfort.enemyLife);
        return null;
      case 'enemyWeakness':
        comfort(Comfort.enemyWeakness);
        return null;
      case 'useItem':
        return Native.useItem(of('id', 0), of('slot', 0));
      case 'writeMantra':
        return Native.writeMantra(of('word', ''));
      case 'moveMantra':
        return Native.moveMantra(of('n', -1), of('how', 0));
      case 'fighterArt':
        return Native.fighterArt(of('number', 0));
      case 'stage':
        return Native.stage();
      default:
        throw MissingPluginException(call.method);
    }
  }
}
