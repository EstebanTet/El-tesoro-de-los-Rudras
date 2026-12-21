import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Hand-drawn icons for the Donkey Kong Country panels: coins, the extra-life
/// balloon, the bonus barrel and the KONG letters.
///
/// They are original vector drawings that evoke the games' items. No sprite
/// or artwork from the games is bundled (the repo is GPLv3 and the game art
/// is not ours to ship).
/// [bonus] and [bear] are the Bonus Coin and Bear Coin of DKC3.
enum DkcCoin { dk, kremkoin, banana, bonus, bear }

/// Greys out an icon for "not collected yet".
class DkcDim extends StatelessWidget {
  const DkcDim({super.key, required this.dim, required this.child});
  final bool dim;
  final Widget child;

  static const _grey = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 0.35, 0,
  ]);

  @override
  Widget build(BuildContext context) =>
      dim ? ColorFiltered(colorFilter: _grey, child: child) : child;
}

class DkcCoinIcon extends StatelessWidget {
  const DkcCoinIcon(this.kind, {super.key, this.size = 40, this.dim = false});
  final DkcCoin kind;
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) => DkcDim(
        dim: dim,
        child: CustomPaint(size: Size.square(size), painter: _CoinPainter(kind)),
      );
}

class DkcBalloonIcon extends StatelessWidget {
  const DkcBalloonIcon({super.key, this.size = 40, this.dim = false});
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) => DkcDim(
        dim: dim,
        child: CustomPaint(size: Size.square(size), painter: const _BalloonPainter()),
      );
}

class DkcBarrelIcon extends StatelessWidget {
  const DkcBarrelIcon({super.key, this.size = 40, this.dim = false});
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) => DkcDim(
        dim: dim,
        child: CustomPaint(size: Size.square(size), painter: const _BarrelPainter()),
      );
}

/// Golden animal token (DKC1): a plaque with the animal's initials.
class DkcTokenIcon extends StatelessWidget {
  const DkcTokenIcon(this.initials, {super.key, this.size = 40, this.dim = false});
  final String initials;
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) => DkcDim(
        dim: dim,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.22),
            border: Border.all(color: const Color(0xFF8A5210), width: size * 0.06),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFF0A0), Color(0xFFF2B630), Color(0xFFB07012)],
            ),
          ),
          child: Text(
            initials,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: size * (initials.length > 1 ? 0.36 : 0.5),
              fontWeight: FontWeight.w900,
              height: 1,
              color: const Color(0xFF5A2E06),
            ),
          ),
        ),
      );
}

/// One golden letter with a dark outline, tilted a little like the bouncing
/// letters in the levels.
class DkcLetter extends StatelessWidget {
  const DkcLetter(this.letter, {super.key, required this.lit, this.size = 64, this.tilt = 0});
  final String letter;
  final bool lit;
  final double size;
  final double tilt;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1);
    final Widget glyph = Stack(
      children: [
        // Outline.
        Text(
          letter,
          style: style.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size / 7
              ..strokeJoin = StrokeJoin.round
              ..color = lit ? const Color(0xFF4A2106) : Colors.white24,
          ),
        ),
        // Fill.
        Text(
          letter,
          style: style.copyWith(
            foreground: lit
                ? (Paint()
                  ..shader = const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFF4B0), Color(0xFFFFC93C), Color(0xFFD9861A)],
                    stops: [0, 0.45, 1],
                  ).createShader(Rect.fromLTWH(0, 0, size * 0.8, size)))
                : (Paint()..color = Colors.white10),
          ),
        ),
      ],
    );
    return Transform.rotate(
      angle: lit ? tilt : 0,
      child: AnimatedScale(
        scale: lit ? 1 : 0.86,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        child: glyph,
      ),
    );
  }
}

// ---- painters ----

class _CoinPainter extends CustomPainter {
  const _CoinPainter(this.kind);
  final DkcCoin kind;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final (light, mid, dark) = switch (kind) {
      DkcCoin.kremkoin => (const Color(0xFFE6E0A0), const Color(0xFFA8A04A), const Color(0xFF55501C)),
      DkcCoin.bonus => (const Color(0xFFF4F4F8), const Color(0xFFB9BCC8), const Color(0xFF5C5F6E)),
      DkcCoin.bear => (const Color(0xFFF2C29A), const Color(0xFFC07040), const Color(0xFF6A3412)),
      _ => (const Color(0xFFFFF0A0), const Color(0xFFF2B630), const Color(0xFF9A5C0C)),
    };

    // Rim.
    canvas.drawCircle(c, r, Paint()..color = dark);
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          colors: [light, mid, dark],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    // Inner face.
    canvas.drawCircle(
      c,
      r * 0.72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..color = dark.withValues(alpha: 0.55),
    );

    switch (kind) {
      case DkcCoin.dk:
        _text(canvas, c, 'DK', r * 0.78, const Color(0xFFB8321A), dark);
      case DkcCoin.kremkoin:
        _text(canvas, c, 'K', r * 1.0, const Color(0xFF3E6B22), dark);
      case DkcCoin.banana:
        _banana(canvas, c, r);
      case DkcCoin.bonus:
        _text(canvas, c, 'B', r * 1.0, const Color(0xFF2F5BBF), dark);
      case DkcCoin.bear:
        _bear(canvas, c, r, dark);
    }

    // Shine.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.82),
      math.pi * 1.05,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * 0.1
        ..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  void _text(Canvas canvas, Offset c, String s, double fontSize, Color fill, Color edge) {
    TextPainter tp(Paint p) => TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(fontFamily: 'Roboto', fontSize: fontSize, fontWeight: FontWeight.w900, height: 1, foreground: p),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
    final stroke = tp(Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = fontSize / 8
      ..strokeJoin = StrokeJoin.round
      ..color = edge);
    final at = c - Offset(stroke.width / 2, stroke.height / 2);
    stroke.paint(canvas, at);
    tp(Paint()..color = fill).paint(canvas, at);
  }

  void _banana(Canvas canvas, Offset c, double r) {
    final path = Path()
      ..moveTo(c.dx - r * 0.45, c.dy - r * 0.35)
      ..quadraticBezierTo(c.dx - r * 0.35, c.dy + r * 0.5, c.dx + r * 0.45, c.dy + r * 0.3)
      ..quadraticBezierTo(c.dx - r * 0.05, c.dy + r * 0.2, c.dx - r * 0.3, c.dy - r * 0.4)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.12
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF6B3A08),
    );
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFE14D));
  }

  void _bear(Canvas canvas, Offset c, double r, Color dark) {
    final face = Paint()..color = const Color(0xFF7A4A22);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.06
      ..color = dark;
    for (final dx in [-0.32, 0.32]) {
      final ear = c + Offset(r * dx, -r * 0.3);
      canvas.drawCircle(ear, r * 0.16, face);
      canvas.drawCircle(ear, r * 0.16, edge);
    }
    canvas.drawCircle(c + Offset(0, r * 0.05), r * 0.36, face);
    canvas.drawCircle(c + Offset(0, r * 0.05), r * 0.36, edge);
    canvas.drawOval(
      Rect.fromCenter(center: c + Offset(0, r * 0.18), width: r * 0.32, height: r * 0.22),
      Paint()..color = const Color(0xFFE8C9A0),
    );
    final eye = Paint()..color = const Color(0xFF241006);
    canvas.drawCircle(c + Offset(-r * 0.13, -r * 0.04), r * 0.05, eye);
    canvas.drawCircle(c + Offset(r * 0.13, -r * 0.04), r * 0.05, eye);
    canvas.drawCircle(c + Offset(0, r * 0.13), r * 0.05, eye);
  }

  @override
  bool shouldRepaint(covariant _CoinPainter old) => old.kind != kind;
}

class _BalloonPainter extends CustomPainter {
  const _BalloonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Rect.fromLTWH(w * 0.18, h * 0.02, w * 0.64, h * 0.7);
    // String.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.5, h * 0.76)
        ..quadraticBezierTo(w * 0.38, h * 0.86, w * 0.52, h * 0.98),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035
        ..color = Colors.white70,
    );
    // Knot.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.44, h * 0.78)
        ..lineTo(w * 0.56, h * 0.78)
        ..lineTo(w * 0.5, h * 0.7)
        ..close(),
      Paint()..color = const Color(0xFF9E1414),
    );
    canvas.drawOval(
      body,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          colors: [Color(0xFFFF8A80), Color(0xFFE53935), Color(0xFF8E0F0F)],
          stops: [0, 0.5, 1],
        ).createShader(body),
    );
    canvas.drawOval(
      Rect.fromLTWH(w * 0.3, h * 0.12, w * 0.14, h * 0.2),
      Paint()..color = Colors.white.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BarrelPainter extends CustomPainter {
  const _BarrelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Path()
      ..moveTo(w * 0.24, h * 0.06)
      ..lineTo(w * 0.76, h * 0.06)
      ..quadraticBezierTo(w * 0.98, h * 0.5, w * 0.76, h * 0.94)
      ..lineTo(w * 0.24, h * 0.94)
      ..quadraticBezierTo(w * 0.02, h * 0.5, w * 0.24, h * 0.06)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF6B3A12), Color(0xFFC07A3A), Color(0xFF6B3A12)],
        ).createShader(Offset.zero & size),
    );
    final hoop = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.06
      ..color = const Color(0xFF3A3A44);
    canvas.save();
    canvas.clipPath(body);
    for (final y in [0.2, 0.8]) {
      canvas.drawLine(Offset(0, h * y), Offset(w, h * y), hoop);
    }
    canvas.restore();
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.04
        ..color = const Color(0xFF3B1E06),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'B',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: h * 0.42,
          fontWeight: FontWeight.w900,
          height: 1,
          color: const Color(0xFFFFD54A),
          shadows: const [Shadow(color: Color(0xFF3B1E06), blurRadius: 2, offset: Offset(1, 1))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
