import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../core/status_text.dart';
import '../profiles/profile_engine.dart';
import 'ram_tools_view.dart';

/// DEV mode: connection, detected game and three tools to find addresses
/// while playing: a live hex view (changed bytes flash for 2 s), a RAM
/// search, and pinned addresses that export as profile JSON.
class DevPage extends GetView<ProfileEngine> {
  const DevPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('dev_title'.tr, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const _Info(),
          const SizedBox(height: 8),
          const _Tabs(),
          const SizedBox(height: 8),
          Expanded(
            child: Obx(() => switch (controller.devTab.value) {
                  DevTab.hex => const Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Controls(),
                        Divider(),
                        Expanded(child: _HexView()),
                      ],
                    ),
                  DevTab.search => const RamSearchView(),
                  DevTab.pinned => const PinnedView(),
                }),
          ),
        ],
      ),
    );
  }
}

class _Tabs extends GetView<ProfileEngine> {
  const _Tabs();

  @override
  Widget build(BuildContext context) {
    return Obx(() => SegmentedButton<DevTab>(
          segments: [
            ButtonSegment(
                value: DevTab.hex,
                icon: const Icon(Icons.grid_on),
                label: Text('tab_hex'.tr)),
            ButtonSegment(
                value: DevTab.search,
                icon: const Icon(Icons.search),
                label: Text('tab_search'.tr)),
            ButtonSegment(
                value: DevTab.pinned,
                icon: const Icon(Icons.push_pin),
                label: Text('tab_pinned'.tr)),
          ],
          selected: {controller.devTab.value},
          onSelectionChanged: (s) => controller.devTab.value = s.first,
          showSelectedIcon: false,
        ));
  }
}

class _Info extends GetView<ProfileEngine> {
  const _Info();

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Obx(() {
      final v = controller.version.value;
      final s = controller.status.value;
      final p = controller.profile.value;
      final err = controller.error.value;
      final ms = controller.lastReadMs.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(v != null ? Icons.link : Icons.link_off,
                size: 18,
                color: v != null ? Colors.greenAccent : Colors.redAccent),
            const SizedBox(width: 6),
            Expanded(child: Text(connectionLabel(version: v, status: s))),
          ]),
          if (v != null) Text('retroarch_version'.trParams({'version': v}), style: small),
          if (s.hasContent) ...[
            Text('game_name'.trParams({'name': s.gameName ?? 'unknown'.tr}), style: small),
            Text('system_name'.trParams({'name': s.system ?? 'unknown'.tr}), style: small),
            Text('crc32_value'.trParams({'crc': s.crc32Hex ?? 'not_reported'.tr}),
                style: small),
            Text(
                p == null
                    ? 'no_profile'.tr
                    : 'profile_detected'.trParams({'name': p.title}),
                style: small),
          ],
          if (controller.readMethod.value.isNotEmpty)
            Text(
                'read_info'.trParams({
                  'method': controller.readMethod.value,
                  'ms': ms == null ? '?' : '$ms',
                  'hz': '${controller.config.value.pollHz}',
                }),
                style: small),
          if (err != null)
            Text('read_error'.trParams({'error': err}),
                style: small?.copyWith(color: Colors.redAccent)),
          if (v == null) Text('connection_help'.tr, style: small),
        ],
      );
    });
  }
}

class _Controls extends GetView<ProfileEngine> {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final len = controller.config.value.hexLength;
      final start = controller.hexStart.value;
      final end = start + len - 1;
      return Row(children: [
        IconButton(
          tooltip: 'page_prev'.tr,
          onPressed: () => controller.shiftHex(-len),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            '\$${_hex(start, 6)} – \$${_hex(end, 6)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 18),
          ),
        ),
        IconButton(
          tooltip: 'page_next'.tr,
          onPressed: () => controller.shiftHex(len),
          icon: const Icon(Icons.chevron_right),
        ),
        const SizedBox(width: 8),
        FilterChip(
          label: Text(controller.frozen.value ? 'frozen'.tr : 'live'.tr),
          selected: controller.frozen.value,
          onSelected: (v) => controller.frozen.value = v,
        ),
      ]);
    });
  }
}

class _HexView extends GetView<ProfileEngine> {
  const _HexView();

  static const _mono = TextStyle(fontFamily: 'monospace', fontSize: 17, height: 1.35);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final data = controller.hexBytes.value;
      final start = controller.hexStart.value;
      final changed = Map.of(controller.changedAt);
      if (data == null) {
        return Center(child: Text('waiting_data'.tr));
      }
      final rows = (data.length + 15) ~/ 16;
      final now = DateTime.now();
      return ListView.builder(
        itemCount: rows,
        itemBuilder: (_, r) => _row(data, start, r, changed, now),
      );
    });
  }

  Widget _row(Uint8List data, int start, int r, Map<int, DateTime> changed,
      DateTime now) {
    final spans = <TextSpan>[
      TextSpan(
          text: '${_hex(start + r * 16, 6)}  ',
          style: const TextStyle(color: Colors.white38)),
    ];
    final ascii = StringBuffer();
    for (var i = 0; i < 16; i++) {
      final idx = r * 16 + i;
      if (idx >= data.length) {
        spans.add(const TextSpan(text: '   '));
        continue;
      }
      final b = data[idx];
      final t = changed[idx];
      final age = t == null ? null : now.difference(t).inMilliseconds;
      final color = age == null
          ? (b == 0 ? Colors.white30 : Colors.white)
          : Color.lerp(Colors.amberAccent, Colors.white, (age / 2000).clamp(0, 1))!;
      spans.add(TextSpan(
          text: '${_hex(b, 2)}${i == 7 ? '  ' : ' '}',
          style: TextStyle(
              color: color,
              fontWeight: age == null ? FontWeight.normal : FontWeight.bold)));
      ascii.write(b >= 0x20 && b < 0x7f ? String.fromCharCode(b) : '.');
    }
    spans.add(TextSpan(
        text: ' $ascii', style: const TextStyle(color: Colors.white38)));
    // Scale the 16-byte row down to the screen width instead of clipping it.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(TextSpan(style: _mono, children: spans), softWrap: false),
    );
  }
}

String _hex(int v, int width) => v.toRadixString(16).toUpperCase().padLeft(width, '0');
