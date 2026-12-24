import 'package:flutter/material.dart';

import '../../ui/app_theme.dart';

/// Face of a character: the painted one that comes with the app (assets/faces, by class).
class RudraFace extends StatelessWidget {
  const RudraFace({super.key, required this.look, this.width = 88});

  static const painted = 15;

  /// Null for who has none.
  static String? asset(int look) => look >= 0 && look < painted ? 'assets/faces/$look.webp' : null;

  final int look;
  final double width;

  @override
  Widget build(BuildContext context) {
    final asset = RudraFace.asset(look);
    return Container(
      width: width,
      height: width * 5 / 4,
      clipBehavior: Clip.antiAlias,
      decoration: Snes.panel(),
      child: asset == null ? null : Image.asset(asset, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
    );
  }
}
