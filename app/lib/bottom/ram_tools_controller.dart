import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../core/memory/block_planner.dart';
import '../core/memory/ram_search.dart';
import '../profiles/profile_engine.dart';

/// WRAM ranges the search can snapshot (SNES bus addresses).
enum SearchRange {
  /// $7E0000-$7E1FFF: mirrored low RAM, where most game variables live.
  low(0x7E0000, 0x2000),

  /// $7E0000-$7EFFFF.
  bank(0x7E0000, 0x10000),

  /// $7E0000-$7FFFFF: all WRAM.
  all(0x7E0000, 0x20000);

  const SearchRange(this.start, this.length);
  final int start;
  final int length;
}

/// One row of search results.
class SearchRow {
  const SearchRow(this.address, this.last, this.live);
  final int address;
  final int last;
  final int? live;
}

/// DEV RAM tools: search (snapshot + filters) and pinned addresses.
///
/// The bottom window is not focusable, so there is no keyboard here: values
/// are entered with +/- buttons.
class RamToolsController extends GetxController {
  RamToolsController({GetStorage? storage}) : _box = storage ?? GetStorage(storageName);

  static const storageName = 'dsnes_dev';
  static const _pinsKey = 'pins';

  /// Candidates are listed (and read live) only below these counts.
  static const listLimit = 500;
  static const liveLimit = 64;
  static const _shownRows = 100;
  static const _chunk = 4096;

  final ProfileEngine engine = Get.find<ProfileEngine>();
  final GetStorage _box;
  static const _channel = MethodChannel('com.sebappz.dsnes/bottom');

  final range = SearchRange.low.obs;
  final width = SearchWidth.u8.obs;
  final value = 0.obs;
  final busy = false.obs;
  final progress = 0.0.obs;
  final count = 0.obs;
  final steps = 0.obs;
  final started = false.obs;
  final rows = <SearchRow>[].obs;
  final error = RxnString();

  final pins = <PinnedAddress>[].obs;
  final pinValues = <PinnedAddress, int?>{}.obs;

  RamSearch? _search;
  final _live = <int, int>{}; // candidate offset -> live value
  Timer? _timer;

  int get maxValue => width.value == SearchWidth.u8 ? 0xFF : 0xFFFF;

  @override
  void onInit() {
    super.onInit();
    final saved = _box.read<String>(_pinsKey);
    if (saved != null) {
      try {
        pins.assignAll((jsonDecode(saved) as List)
            .map(PinnedAddress.fromJson)
            .whereType<PinnedAddress>());
      } catch (_) {}
    }
    _restartTimer();
    ever(engine.config, (_) => _restartTimer());
  }

  void _restartTimer() {
    _timer?.cancel();
    final ms = (1000 / engine.config.value.pollHz).round();
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) => _liveTick());
  }

  bool get _canRead => engine.connected && engine.status.value.hasContent;

  // ---- search ----

  void setRange(SearchRange r) {
    if (!started.value) range.value = r;
  }

  void setWidth(SearchWidth w) {
    if (started.value) return;
    width.value = w;
    value.value = value.value.clamp(0, maxValue);
  }

  void stepValue(int delta) =>
      value.value = (value.value + delta).clamp(0, maxValue);

  Future<void> newSearch() async {
    final snap = await _snapshot();
    if (snap == null) return;
    _search = RamSearch(base: range.value.start, width: width.value)..start(snap);
    _publish();
  }

  Future<void> applyFilter(SearchFilter f) async {
    final s = _search;
    if (s == null || busy.value) return;
    final snap = await _snapshot();
    if (snap == null) return;
    s.apply(f, snap, value: value.value);
    _live.clear();
    _publish();
  }

  void reset() {
    _search?.reset();
    _search = null;
    _live.clear();
    _publish();
  }

  void discard(int address) {
    final s = _search;
    if (s == null) return;
    s.remove(address - s.base);
    _live.remove(address - s.base);
    _publish();
  }

  Future<Uint8List?> _snapshot() async {
    final src = engine.source;
    if (src == null || !_canRead) {
      error.value = 'not_connected_search';
      return null;
    }
    busy.value = true;
    progress.value = 0;
    error.value = null;
    try {
      final r = range.value;
      final out = BytesBuilder(copy: false);
      for (var off = 0; off < r.length; off += _chunk) {
        final n = (r.length - off).clamp(0, _chunk);
        final data = await src.read(r.start + off, n);
        if (data == null || data.length < n) {
          error.value = src.lastError ?? 'timeout';
          return null;
        }
        out.add(data);
        progress.value = (off + n) / r.length;
      }
      return out.takeBytes();
    } finally {
      busy.value = false;
    }
  }

  void _publish() {
    final s = _search;
    started.value = s?.started ?? false;
    count.value = s?.count ?? 0;
    steps.value = s?.steps ?? 0;
    _logCandidates(s);
    if (s == null || s.count > listLimit) {
      rows.clear();
      return;
    }
    rows.assignAll(s.candidates.take(_shownRows).map(
        (off) => SearchRow(s.base + off, s.lastValue(off), _live[off])));
  }

  /// The bottom window shows few rows, so a short candidate list also goes
  /// to the log (adb logcat -s flutter), with each value at this step.
  void _logCandidates(RamSearch? s) {
    if (s == null || !s.started || s.count > 2000) return;
    final b = StringBuffer('dsnes_search step ${s.steps} count ${s.count}:');
    for (final off in s.candidates) {
      final v = s.lastValue(off);
      b.write(' ${(s.base + off).toRadixString(16)}=${v.toRadixString(16)}');
    }
    final text = b.toString();
    for (var i = 0; i < text.length; i += 800) {
      debugPrint(text.substring(i, (i + 800).clamp(0, text.length)));
    }
  }

  // ---- pins ----

  bool isPinned(int address) =>
      pins.any((p) => p.address == address && p.width == width.value);

  void togglePin(int address, [SearchWidth? w]) {
    final p = PinnedAddress(address: address, width: w ?? width.value);
    if (!pins.remove(p)) pins.add(p);
    pins.sort((a, b) => a.address.compareTo(b.address));
    _box.write(_pinsKey, jsonEncode(pins.map((p) => p.toJson()).toList()));
  }

  Future<void> copyJson(Iterable<PinnedAddress> which) async {
    final list = which.map((p) => p.toWatchJson()).toList();
    final text = const JsonEncoder.withIndent('  ')
        .convert(list.length == 1 ? list.first : list);
    // Clipboard.setData needs a PlatformPlugin, which only an activity
    // provides; the bottom engine has none, so native code copies it.
    await _channel.invokeMethod('copyText', text);
    Get.rawSnackbar(message: 'copied'.tr, duration: const Duration(seconds: 2));
  }

  // ---- live values (pins, and candidates when few) ----

  bool _liveBusy = false;

  Future<void> _liveTick() async {
    if (_liveBusy || busy.value || engine.devTab.value == DevTab.hex) return;
    final src = engine.source;
    if (src == null || !_canRead || engine.frozen.value) return;
    _liveBusy = true;
    try {
      final ranges = <(int, int)>[
        for (final p in pins) (p.address, p.width.bytes),
      ];
      final s = _search;
      final liveCands = s != null && s.count <= liveLimit;
      if (liveCands) {
        for (final off in s.candidates) {
          ranges.add((s.base + off, s.width.bytes));
        }
      }
      if (ranges.isEmpty) return;
      final reads = <MemoryBlock, Uint8List?>{};
      for (final b in BlockPlanner.plan(ranges)) {
        reads[b] = await src.read(b.start, b.length);
      }
      int? valueAt(int address, SearchWidth w) {
        for (final e in reads.entries) {
          final d = e.value;
          final off = address - e.key.start;
          if (d != null && off >= 0 && off + w.bytes <= d.length) {
            return w.read(d, off);
          }
        }
        return null;
      }

      pinValues.assignAll({for (final p in pins) p: valueAt(p.address, p.width)});
      if (liveCands && identical(s, _search)) {
        for (final off in s.candidates) {
          final v = valueAt(s.base + off, s.width);
          if (v != null) _live[off] = v;
        }
        _publish();
      }
    } finally {
      _liveBusy = false;
    }
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }
}
