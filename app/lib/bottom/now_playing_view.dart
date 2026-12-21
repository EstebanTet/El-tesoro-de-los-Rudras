import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../library/cover_service.dart';
import '../ui/app_theme.dart';

/// Bottom screen while the game is in a menu (title screen, map, ...) or
/// when its profile cannot tell: the box art the library cached for the
/// running game, framed like a cartridge label.
class NowPlayingView extends StatelessWidget {
  const NowPlayingView({super.key, required this.gameName, this.subtitle});

  /// ROM name without extension, as the emulator reports it.
  final String? gameName;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final name = gameName;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Container(
                decoration: Snes.panel(color: Snes.surface),
                padding: const EdgeInsets.all(10),
                child: name == null
                    ? const _Logo()
                    : FutureBuilder<Uint8List?>(
                        future: CoverService.cachedFor(name),
                        builder: (_, snap) => snap.data == null
                            ? const _Logo()
                            : Image.memory(snap.data!, fit: BoxFit.contain, gaplessPlayback: true),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            name ?? 'waiting_game'.tr,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleLarge,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(subtitle!, textAlign: TextAlign.center, style: t.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(48),
        child: ButtonDots(size: 56),
      );
}
