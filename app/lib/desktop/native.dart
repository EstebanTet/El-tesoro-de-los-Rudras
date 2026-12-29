import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _Text = Pointer<Utf8>;

/// The emulator with the port's own code: librudras.so (linux/native/api.cpp), the same one
/// that Kotlin calls on Android. What takes long goes in another isolate, which opens it again.
abstract final class Native {
  static final _lib = DynamicLibrary.open('librudras.so');

  static final _free = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('rudras_free');

  static void Function() _plain(String name) => _lib.lookupFunction<Void Function(), void Function()>(name);
  static int Function() _number(String name) => _lib.lookupFunction<Int32 Function(), int Function()>(name);
  static void Function(int) _set(String name) => _lib.lookupFunction<Void Function(Int32), void Function(int)>(name);
  static void Function(int, int) _set2(String name) =>
      _lib.lookupFunction<Void Function(Int32, Int32), void Function(int, int)>(name);

  static String? _taken(_Text p) {
    if (p == nullptr) return null;
    final bytes = p.cast<Uint8>().asTypedList(p.length);
    final text = utf8.decode(bytes, allowMalformed: true);
    _free(p.cast());
    return text;
  }

  static Uint8List? _bytes(Pointer<Uint8> Function(Pointer<Int32>) ask) => using((arena) {
        final size = arena<Int32>();
        final p = ask(size);
        if (p == nullptr) return null;
        final out = Uint8List.fromList(p.asTypedList(size.value));
        _free(p.cast());
        return out;
      });

  // ---- the game ----

  static bool start(String rom, String saves, String system) => using((a) => _lib
      .lookupFunction<Int32 Function(_Text, _Text, _Text), int Function(_Text, _Text, _Text)>('rudras_start')(
          rom.toNativeUtf8(allocator: a), saves.toNativeUtf8(allocator: a), system.toNativeUtf8(allocator: a)) != 0);
  static final stop = _plain('rudras_stop');
  static final playGame = _plain('rudras_play_game');
  static final _pause = _set('rudras_pause');
  static void pause(bool on) => _pause(on ? 1 : 0);
  static final _hush = _set('rudras_hush');
  static void hush(bool on) => _hush(on ? 1 : 0);
  static final _rewind = _set('rudras_set_rewind');
  static void rewind(bool on) => _rewind(on ? 1 : 0);
  static final _wide = _set('rudras_set_wide_maps');
  static void wideMaps(bool on) => _wide(on ? 1 : 0);
  static final speed = _set('rudras_set_speed');
  static final fastVolume = _set('rudras_set_fast_volume');
  static final buttons = _set('rudras_set_buttons');
  static final show = _set2('rudras_show');
  static final windowColors = _set2('rudras_set_window_colors');

  static void _path(String name, String path) =>
      using((a) => _lib.lookupFunction<Void Function(_Text), void Function(_Text)>(name)(path.toNativeUtf8(allocator: a)));
  static void mapFile(String path) => _path('rudras_set_map_file', path);
  static void autosavePrefix(String path) => _path('rudras_set_autosave_prefix', path);
  static void filter(String path) => _path('rudras_set_filter', path);
  static void stageFiles(String prefix, String pictures) => using((a) => _lib
      .lookupFunction<Void Function(_Text, _Text, Int32), void Function(_Text, _Text, int)>('rudras_set_stage')(
          prefix.toNativeUtf8(allocator: a), pictures.toNativeUtf8(allocator: a), 1));

  static void comforts({
    required bool battle, required bool items, required bool saves, required bool run,
    required int text, required bool towns, required bool mantras,
  }) {
    int n(bool on) => on ? 1 : 0;
    _lib.lookupFunction<Void Function(Int32, Int32, Int32, Int32, Int32, Int32, Int32, Int32),
        void Function(int, int, int, int, int, int, int, int)>('rudras_set_comforts')(
        n(battle), n(items), n(saves), n(run), 1, text, n(towns), n(mantras));
  }

  /// Address and value, address and value...
  static void cheats(List<int> codes) => using((a) {
        final p = a<Int32>(codes.length + 1);
        p.asTypedList(codes.length + 1).setAll(0, codes);
        _lib.lookupFunction<Void Function(Pointer<Int32>, Int32), void Function(Pointer<Int32>, int)>('rudras_set_cheats')(p, codes.length);
      });

  static bool _file(String name, String path) =>
      using((a) => _lib.lookupFunction<Int32 Function(_Text), int Function(_Text)>(name)(path.toNativeUtf8(allocator: a)) != 0);
  static Future<bool> saveState(String path) => Isolate.run(() => _file('rudras_save_state', path));
  static Future<bool> loadState(String path) => Isolate.run(() => _file('rudras_load_state', path));
  static Future<bool> reset() => Isolate.run(() => _number('rudras_reset')() != 0);

  /// State (-1: it could not be opened), frames a second, milliseconds each, width, height, sound and gaps in it.
  static List<double> stats() => using((a) {
        final p = a<Float>(7);
        _lib.lookupFunction<Void Function(Pointer<Float>), void Function(Pointer<Float>)>('rudras_stats')(p);
        return p.asTypedList(7).toList();
      });

  static bool get hasFilters => _number('rudras_has_filters')() != 0;

  // ---- what the panel asks for: EmuNative.kt ----

  static int get state => _number('rudras_state')();
  static Uint8List? readWram(int offset, int length) => _bytes((size) => _lib
      .lookupFunction<Pointer<Uint8> Function(Int32, Int32, Pointer<Int32>), Pointer<Uint8> Function(int, int, Pointer<Int32>)>(
          'rudras_read_wram')(offset, length, size));
  static bool playSong(int song) => _lib.lookupFunction<Int32 Function(Int32), int Function(int)>('rudras_play_song')(song) != 0;

  /// Song, preparation in per cent, and whether the title is on sight.
  static List<int> stage() => using((a) {
        final p = a<Int32>(3);
        _lib.lookupFunction<Void Function(Pointer<Int32>), void Function(Pointer<Int32>)>('rudras_stage')(p);
        return p.asTypedList(3).toList();
      });
  static Uint8List? map(int version, bool area) => _bytes((size) => _lib
      .lookupFunction<Pointer<Uint8> Function(Int32, Int32, Pointer<Int32>), Pointer<Uint8> Function(int, int, Pointer<Int32>)>(
          'rudras_map')(version, area ? 1 : 0, size));
  static void travel(bool area, int x, int y) =>
      _lib.lookupFunction<Void Function(Int32, Int32, Int32), void Function(int, int, int)>('rudras_travel')(area ? 1 : 0, x, y);
  static String battle() => _taken(_lib.lookupFunction<_Text Function(), _Text Function()>('rudras_battle')()) ?? '';
  static String journal(int version) =>
      _taken(_lib.lookupFunction<_Text Function(Int32), _Text Function(int)>('rudras_journal')(version)) ?? '';
  static void hand(int phase, int row, int page) =>
      _lib.lookupFunction<Void Function(Int32, Int32, Int32), void Function(int, int, int)>('rudras_hand')(phase, row, page);
  static Uint8List? fighterArt(int number) => _bytes((size) => _lib
      .lookupFunction<Pointer<Uint8> Function(Int32, Pointer<Int32>), Pointer<Uint8> Function(int, Pointer<Int32>)>(
          'rudras_fighter_art')(number, size));

  static int _two(String name, int a, int b) =>
      _lib.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>(name)(a, b);
  static Future<bool> useItem(int id, int slot) => Isolate.run(() => _two('rudras_use_item', id, slot) != 0);
  static Future<bool> moveMantra(int n, int how) => Isolate.run(() => _two('rudras_move_mantra', n, how) != 0);
  static bool get asks => _lib.lookupFunction<Int32 Function(), int Function()>('rudras_asks')() != 0;
  static Future<bool> menu(bool wear, int a, int b, int c) => Isolate.run(() =>
      _lib.lookupFunction<Int32 Function(Int32, Int32, Int32, Int32), int Function(int, int, int, int)>('rudras_menu')(wear ? 1 : 0, a, b, c) != 0);
  static Future<int> writeMantra(String word) => Isolate.run(() => using(
      (a) => _lib.lookupFunction<Int32 Function(_Text), int Function(_Text)>('rudras_write_mantra')(word.toNativeUtf8(allocator: a))));

  // ---- gamepads ----

  static NativeCallable<Void Function(Int32)>? _pad;

  /// See rudras_pad_start in linux/native/rudras.h.
  static void listenPad(void Function(int) changed) {
    _pad = NativeCallable<Void Function(Int32)>.listener(changed);
    _lib.lookupFunction<Void Function(Pointer<NativeFunction<Void Function(Int32)>>),
        void Function(Pointer<NativeFunction<Void Function(Int32)>>)>('rudras_pad_start')(_pad!.nativeFunction);
  }
}
