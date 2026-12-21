import 'dart:typed_data';

/// How a search step compares each candidate's new value with its previous
/// one (or with a fixed value).
enum SearchFilter {
  changed,
  unchanged,
  increased,
  decreased,
  equalTo,
  notEqualTo,
}

/// Width of the values being searched.
enum SearchWidth {
  u8(1),
  u16le(2);

  const SearchWidth(this.bytes);
  final int bytes;

  int read(Uint8List data, int offset) => this == u8
      ? data[offset]
      : data[offset] | (data[offset + 1] << 8);
}

/// Classic "cheat search" over a memory range: take a snapshot, then keep
/// narrowing the candidate addresses with comparisons against the next
/// snapshot. Pure logic, no I/O.
class RamSearch {
  RamSearch({required this.base, required this.width});

  /// Bus address of byte 0 of the snapshots.
  final int base;
  final SearchWidth width;

  Uint8List? _last;
  Int32List? _candidates; // offsets into the snapshot; null = not started
  int _steps = 0;

  bool get started => _last != null;
  int get steps => _steps;
  int get count => _candidates?.length ?? 0;

  /// Candidate offsets (ascending).
  Int32List get candidates => _candidates ?? Int32List(0);

  /// Value of candidate at [offset] in the last snapshot.
  int lastValue(int offset) => width.read(_last!, offset);

  /// Starts a new search: every aligned position in [snapshot] is a
  /// candidate. 16-bit searches consider every byte offset (values may be
  /// unaligned in SNES RAM).
  void start(Uint8List snapshot) {
    _last = snapshot;
    final n = snapshot.length - width.bytes + 1;
    _candidates = Int32List(n < 0 ? 0 : n);
    for (var i = 0; i < _candidates!.length; i++) {
      _candidates![i] = i;
    }
    _steps = 0;
  }

  /// Keeps only the candidates that pass [filter] going from the previous
  /// snapshot to [snapshot]. [value] is needed for [SearchFilter.equalTo]
  /// and [SearchFilter.notEqualTo]. Returns the new candidate count.
  int apply(SearchFilter filter, Uint8List snapshot, {int? value}) {
    final prev = _last;
    final cands = _candidates;
    if (prev == null || cands == null) {
      throw StateError('search not started');
    }
    if ((filter == SearchFilter.equalTo || filter == SearchFilter.notEqualTo) &&
        value == null) {
      throw ArgumentError('value required for $filter');
    }
    final kept = <int>[];
    final limit = snapshot.length - width.bytes;
    for (final off in cands) {
      if (off > limit) continue; // snapshot came back shorter
      final a = width.read(prev, off);
      final b = width.read(snapshot, off);
      final keep = switch (filter) {
        SearchFilter.changed => a != b,
        SearchFilter.unchanged => a == b,
        SearchFilter.increased => b > a,
        SearchFilter.decreased => b < a,
        SearchFilter.equalTo => b == value,
        SearchFilter.notEqualTo => b != value,
      };
      if (keep) kept.add(off);
    }
    _candidates = Int32List.fromList(kept);
    _last = snapshot;
    _steps++;
    return kept.length;
  }

  /// Drops one candidate (user ruled it out).
  void remove(int offset) {
    final c = _candidates;
    if (c == null) return;
    _candidates = Int32List.fromList(c.where((o) => o != offset).toList());
  }

  void reset() {
    _last = null;
    _candidates = null;
    _steps = 0;
  }
}

/// An address the user pinned while searching, exported as a profile
/// `watch` entry.
class PinnedAddress {
  const PinnedAddress({required this.address, required this.width});

  final int address;
  final SearchWidth width;

  String get hexAddress => '0x${address.toRadixString(16).toUpperCase().padLeft(6, '0')}';

  /// Same shape as entries in `assets/profiles/<game>.json`. The id and
  /// meaning are left for a human to fill in.
  Map<String, dynamic> toWatchJson() => {
        'id': 'TODO',
        'address': hexAddress,
        'decoder': width.name,
        'todo': 'Describe what this value is',
        'source': 'DSnes RAM search (confirm before committing)',
      };

  Map<String, dynamic> toJson() => {'address': address, 'width': width.name};

  static PinnedAddress? fromJson(Object? j) {
    if (j is! Map) return null;
    final a = (j['address'] as num?)?.toInt();
    final w = SearchWidth.values.where((x) => x.name == j['width']).firstOrNull;
    if (a == null || w == null) return null;
    return PinnedAddress(address: a, width: w);
  }

  @override
  bool operator ==(Object other) =>
      other is PinnedAddress && other.address == address && other.width == width;

  @override
  int get hashCode => Object.hash(address, width);
}
