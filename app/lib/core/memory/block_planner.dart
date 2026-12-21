/// Groups nearby addresses into few contiguous reads, so a profile with
/// many watched bytes costs one or two UDP round trips per poll.
class MemoryBlock {
  const MemoryBlock(this.start, this.length);
  final int start;
  final int length;
  int get end => start + length;

  @override
  String toString() =>
      'MemoryBlock(\$${start.toRadixString(16)}, $length)';

  @override
  bool operator ==(Object other) =>
      other is MemoryBlock && other.start == start && other.length == length;

  @override
  int get hashCode => Object.hash(start, length);
}

class BlockPlanner {
  BlockPlanner._();

  /// [ranges] are (address, size) pairs. Two ranges merge when the gap
  /// between them is at most [maxGap] bytes and the merged block stays within
  /// [maxBlock] bytes.
  static List<MemoryBlock> plan(
    Iterable<(int, int)> ranges, {
    int maxGap = 32,
    int maxBlock = 512,
  }) {
    final sorted = ranges.where((r) => r.$2 > 0).toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    final blocks = <MemoryBlock>[];
    int? start;
    var end = 0;
    for (final (addr, size) in sorted) {
      final rEnd = addr + size;
      if (start != null &&
          addr - end <= maxGap &&
          (rEnd > end ? rEnd : end) - start <= maxBlock) {
        if (rEnd > end) end = rEnd;
        continue;
      }
      if (start != null) blocks.add(MemoryBlock(start, end - start));
      start = addr;
      end = rEnd;
    }
    if (start != null) blocks.add(MemoryBlock(start, end - start));
    return blocks;
  }
}
