import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/memory/ram_search.dart';
import 'ram_tools_controller.dart';

String _hex(int v, int width) => v.toRadixString(16).toUpperCase().padLeft(width, '0');

String _val(int? v, SearchWidth w) =>
    v == null ? '?' : '$v (\$${_hex(v, w.bytes * 2)})';

const _mono = TextStyle(fontFamily: 'monospace', fontSize: 16);

/// Search tab: snapshot a WRAM range, narrow candidates step by step.
class RamSearchView extends GetView<RamToolsController> {
  const RamSearchView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Obx(() {
      final c = controller;
      final started = c.started.value;
      final busy = c.busy.value;
      final w = c.width.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<SearchRange>(
                segments: [
                  ButtonSegment(value: SearchRange.low, label: Text('range_low'.tr)),
                  ButtonSegment(value: SearchRange.bank, label: Text('range_bank'.tr)),
                  ButtonSegment(value: SearchRange.all, label: Text('range_all'.tr)),
                ],
                selected: {c.range.value},
                onSelectionChanged:
                    started || busy ? null : (s) => c.setRange(s.first),
                showSelectedIcon: false,
              ),
              SegmentedButton<SearchWidth>(
                segments: [
                  ButtonSegment(value: SearchWidth.u8, label: Text('width_8'.tr)),
                  ButtonSegment(value: SearchWidth.u16le, label: Text('width_16'.tr)),
                ],
                selected: {w},
                onSelectionChanged:
                    started || busy ? null : (s) => c.setWidth(s.first),
                showSelectedIcon: false,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                busy
                    ? 'search_reading'
                        .trParams({'percent': '${(c.progress.value * 100).round()}'})
                    : started
                        ? 'search_status'.trParams({
                            'count': '${c.count.value}',
                            'step': '${c.steps.value}',
                          })
                        : 'search_idle'.tr,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            FilledButton.tonal(
              onPressed: busy ? null : c.newSearch,
              child: Text('search_new'.tr),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: busy || !started ? null : c.reset,
              child: Text('search_reset'.tr),
            ),
          ]),
          if (busy) LinearProgressIndicator(value: c.progress.value),
          if (c.error.value != null)
            Text(
              c.error.value == 'not_connected_search'
                  ? 'not_connected_search'.tr
                  : 'search_failed'.trParams({'error': c.error.value!}),
              style: const TextStyle(color: Colors.redAccent),
            ),
          if (started) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (f, key) in const [
                (SearchFilter.changed, 'filter_changed'),
                (SearchFilter.unchanged, 'filter_unchanged'),
                (SearchFilter.increased, 'filter_increased'),
                (SearchFilter.decreased, 'filter_decreased'),
              ])
                OutlinedButton(
                  onPressed: busy ? null : () => c.applyFilter(f),
                  child: Text(key.tr),
                ),
            ]),
            const SizedBox(height: 8),
            _ValueStepper(),
            const SizedBox(height: 4),
            Text('search_hint'.tr,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.outline)),
          ],
          const Divider(),
          Expanded(child: _Results()),
        ],
      );
    });
  }
}

class _ValueStepper extends GetView<RamToolsController> {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller;
      final v = c.value.value;
      final busy = c.busy.value;
      Widget step(int d) => IconButton.outlined(
            onPressed: () => c.stepValue(d),
            icon: Text(d > 0 ? '+$d' : '$d'),
          );
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('search_value'.tr),
          step(-16),
          step(-1),
          SizedBox(
            width: 120,
            child: Text(_val(v, c.width.value),
                textAlign: TextAlign.center, style: _mono),
          ),
          step(1),
          step(16),
          FilledButton.tonal(
            onPressed: busy ? null : () => c.applyFilter(SearchFilter.equalTo),
            child: Text('filter_equal'.trParams({'value': '$v'})),
          ),
          FilledButton.tonal(
            onPressed: busy ? null : () => c.applyFilter(SearchFilter.notEqualTo),
            child: Text('filter_not_equal'.trParams({'value': '$v'})),
          ),
        ],
      );
    });
  }
}

class _Results extends GetView<RamToolsController> {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller;
      if (!c.started.value) return const SizedBox.shrink();
      if (c.count.value == 0) return Center(child: Text('search_none'.tr));
      if (c.count.value > RamToolsController.listLimit) {
        return Center(child: Text('search_too_many'.tr));
      }
      final w = c.width.value;
      final rows = c.rows.toList();
      // Read pins so rows rebuild when one is toggled.
      c.pins.length;
      return ListView.builder(
        itemCount: rows.length,
        itemBuilder: (_, i) {
          final r = rows[i];
          final pinned = c.isPinned(r.address);
          return Row(children: [
            Text('\$${_hex(r.address, 6)}', style: _mono),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                r.live == null
                    ? _val(r.last, w)
                    : '${_val(r.last, w)} → ${_val(r.live, w)}',
                style: _mono,
              ),
            ),
            IconButton(
              tooltip: pinned ? 'unpin'.tr : 'pin'.tr,
              onPressed: () => c.togglePin(r.address),
              icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
            ),
            IconButton(
              tooltip: 'discard'.tr,
              onPressed: () => c.discard(r.address),
              icon: const Icon(Icons.close),
            ),
          ]);
        },
      );
    });
  }
}

/// Pinned tab: live values of pinned addresses, copy as profile JSON.
class PinnedView extends GetView<RamToolsController> {
  const PinnedView({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final c = controller;
      final pins = c.pins.toList();
      final values = Map.of(c.pinValues);
      if (pins.isEmpty) return Center(child: Text('pinned_empty'.tr));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: () => c.copyJson(pins),
              icon: const Icon(Icons.copy_all),
              label: Text('copy_all_json'.tr),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: pins.length,
              itemBuilder: (_, i) {
                final p = pins[i];
                return Row(children: [
                  Text('\$${_hex(p.address, 6)}', style: _mono),
                  const SizedBox(width: 12),
                  Text(p.width == SearchWidth.u8 ? 'width_8'.tr : 'width_16'.tr),
                  const SizedBox(width: 16),
                  Expanded(child: Text(_val(values[p], p.width), style: _mono)),
                  IconButton(
                    tooltip: 'copy_json'.tr,
                    onPressed: () => c.copyJson([p]),
                    icon: const Icon(Icons.copy),
                  ),
                  IconButton(
                    tooltip: 'unpin'.tr,
                    onPressed: () => c.togglePin(p.address, p.width),
                    icon: const Icon(Icons.push_pin),
                  ),
                ]);
              },
            ),
          ),
        ],
      );
    });
  }
}
