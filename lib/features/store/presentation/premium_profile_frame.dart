import 'dart:math' as math;
import 'package:flutter/material.dart';

class PremiumProfileFrame extends StatelessWidget {
  const PremiumProfileFrame({
    super.key,
    required this.frameKey,
    required this.size,
    required this.child,
  });

  final String? frameKey;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final key = frameKey ?? '';
    if (key.isEmpty) return SizedBox(width: size, height: size, child: child);
    final colors = _colorsFor(key);
    final inset = size * .105;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _PremiumFramePainter(key: key, colors: colors),
          ),
          Padding(
            padding: EdgeInsets.all(inset),
            child: ClipOval(
              child: SizedBox(width: size - inset * 2, height: size - inset * 2, child: child),
            ),
          ),
        ],
      ),
    );
  }

  static List<Color> _colorsFor(String key) {
    if (key == 'frame_clan_sigil') {
      return const [Color(0xFFBDEBFF), Color(0xFF4BB9E8), Color(0xFF334D85)];
    }
    if (key == 'frame_clan_sovereign') {
      return const [Color(0xFFFFF0A8), Color(0xFFFFB52E), Color(0xFF8A3F9D)];
    }
    if (key.contains('season_champion') || key.contains('eternal')) {
      return const [Color(0xFFFFF0A8), Color(0xFFFFB52E), Color(0xFF8A4BDA)];
    }
    if (key.contains('obsidian')) {
      return const [Color(0xFF171923), Color(0xFFFFC857), Color(0xFF6D5A36)];
    }
    if (key.contains('celestial')) {
      return const [Color(0xFF38BFEA), Color(0xFF9B83FF), Color(0xFFFFD978)];
    }
    if (key.contains('aurora')) {
      return const [Color(0xFF52E7D5), Color(0xFF6E8CFF), Color(0xFFFFD978)];
    }
    if (key.contains('nebula')) {
      return const [Color(0xFF6B43B8), Color(0xFF2B8FC4), Color(0xFFE6A7FF)];
    }
    return const [Color(0xFF6B43B8), Color(0xFFFFC857), Color(0xFF38BFEA)];
  }
}

class _PremiumFramePainter extends CustomPainter {
  const _PremiumFramePainter({required this.key, required this.colors});
  final String key;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * .405;
    final gold = const Color(0xFFFFE6A0);
    final stroke = size.width * .045;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = SweepGradient(colors: [...colors, colors.first]).createShader(
        Rect.fromCircle(center: c, radius: r),
      );

    if (key.contains('obsidian')) {
      final path = Path();
      for (var i = 0; i < 8; i++) {
        final a = -math.pi / 2 + i * math.pi / 4;
        final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
        if (i == 0) { path.moveTo(p.dx, p.dy); } else { path.lineTo(p.dx, p.dy); }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = const Color(0xFF171923)..style = PaintingStyle.stroke..strokeWidth = stroke * 2.2);
      canvas.drawPath(path, base);
      final rivet = Paint()..color = gold;
      for (var i = 0; i < 8; i++) {
        final a = -math.pi / 2 + i * math.pi / 4;
        canvas.drawCircle(c + Offset(math.cos(a) * r, math.sin(a) * r), size.width * .025, rivet);
      }
    } else if (key.contains('celestial')) {
      canvas.drawCircle(c, r, base);
      final orbit = Paint()..color = colors[0]..style = PaintingStyle.stroke..strokeWidth = stroke * .48;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-.55);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 2.45, height: r * 1.12), orbit);
      canvas.restore();
      _diamond(canvas, Offset(c.dx, c.dy - r * 1.05), size.width * .09, gold);
      _diamond(canvas, Offset(c.dx + r * .93, c.dy + r * .28), size.width * .055, colors[0]);
    } else if (key.contains('nebula')) {
      canvas.drawCircle(c, r * .91, base);
      final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke * .75
        ..color = colors[2];
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.14), -.8, 2.2, false, arc);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.14), 2.3, 1.55, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = stroke * .75..color = colors[0]);
      for (var i = 0; i < 3; i++) {
        final a = -1.3 + i * 1.55;
        canvas.drawCircle(c + Offset(math.cos(a) * r * 1.13, math.sin(a) * r * 1.13),
          size.width * (i == 1 ? .035 : .022), Paint()..color = colors[(i + 1) % colors.length]);
      }
    } else if (key.contains('aurora')) {
      canvas.drawCircle(c, r * .92, base);
      final diamond = Path()
        ..moveTo(c.dx, c.dy - r * 1.18)
        ..quadraticBezierTo(c.dx + r * .48, c.dy - r * .35, c.dx + r * 1.05, c.dy)
        ..quadraticBezierTo(c.dx + r * .48, c.dy + r * .35, c.dx, c.dy + r * 1.18)
        ..quadraticBezierTo(c.dx - r * .48, c.dy + r * .35, c.dx - r * 1.05, c.dy)
        ..quadraticBezierTo(c.dx - r * .48, c.dy - r * .35, c.dx, c.dy - r * 1.18)
        ..close();
      canvas.drawPath(diamond, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke * .75..color = colors[0]);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.23), math.pi * .12, math.pi * .76, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = stroke * .45..color = colors[2]);
    } else if (key == 'frame_clan_sigil') {
      // Clan Sigil: a compact heraldic shield crest with a double steel ring.
      canvas.drawCircle(c, r * .94, Paint()
        ..style = PaintingStyle.stroke..strokeWidth = stroke * 1.8
        ..color = const Color(0xFF243B68));
      canvas.drawCircle(c, r * .94, base);
      canvas.drawCircle(c, r * .80, Paint()
        ..style = PaintingStyle.stroke..strokeWidth = stroke * .42
        ..color = const Color(0xFFBDEBFF).withValues(alpha: .9));
      final shield = Path()
        ..moveTo(c.dx, c.dy - r * 1.22)
        ..lineTo(c.dx + r * .34, c.dy - r * .92)
        ..lineTo(c.dx + r * .29, c.dy - r * .57)
        ..quadraticBezierTo(c.dx, c.dy - r * .32, c.dx - r * .29, c.dy - r * .57)
        ..lineTo(c.dx - r * .34, c.dy - r * .92)
        ..close();
      canvas.drawPath(shield, Paint()..shader = LinearGradient(
        colors: const [Color(0xFFBDEBFF), Color(0xFF368AC8), Color(0xFF253D78)],
      ).createShader(Rect.fromCircle(center: c.translate(0, -r * .8), radius: r * .5)));
      canvas.drawPath(shield, Paint()..style = PaintingStyle.stroke
        ..strokeWidth = 1.1..color = const Color(0xFFE7F8FF));
      canvas.drawCircle(c + Offset(-r * .94, 0), size.width * .035, Paint()..color = gold);
      canvas.drawCircle(c + Offset(r * .94, 0), size.width * .035, Paint()..color = gold);
      final sigil = Path()
        ..moveTo(c.dx, c.dy - r * .91)
        ..lineTo(c.dx + r * .12, c.dy - r * .72)
        ..lineTo(c.dx, c.dy - r * .54)
        ..lineTo(c.dx - r * .12, c.dy - r * .72)
        ..close();
      canvas.drawPath(sigil, Paint()..color = Colors.white);
    } else if (key == 'frame_clan_sovereign') {
      // Sovereign: a gold imperial diadem and laurel flourishes.
      canvas.drawCircle(c, r * .94, Paint()
        ..style = PaintingStyle.stroke..strokeWidth = stroke * 2.0
        ..color = const Color(0xFF5C2C79));
      canvas.drawCircle(c, r * .94, base);
      final laurel = Paint()..style = PaintingStyle.stroke
        ..strokeWidth = stroke * .72..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFD166);
      for (var side in [-1.0, 1.0]) {
        final stem = Path()
          ..moveTo(c.dx + side * r * .68, c.dy + r * .48)
          ..quadraticBezierTo(c.dx + side * r * 1.13, c.dy + r * .08, c.dx + side * r * .72, c.dy - r * .55);
        canvas.drawPath(stem, laurel);
        for (var i = 0; i < 4; i++) {
          final y = c.dy + r * (.28 - i * .2);
          final x = c.dx + side * r * (.82 + .13 * math.sin(i * .7));
          final leaf = Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x + side * r * .25, y - r * .1, x + side * r * .28, y - r * .28);
          canvas.drawPath(leaf, laurel);
        }
      }
      final crown = Path()
        ..moveTo(c.dx - r * .43, c.dy - r * .86)
        ..lineTo(c.dx - r * .35, c.dy - r * 1.28)
        ..lineTo(c.dx - r * .08, c.dy - r * 1.02)
        ..lineTo(c.dx, c.dy - r * 1.34)
        ..lineTo(c.dx + r * .08, c.dy - r * 1.02)
        ..lineTo(c.dx + r * .35, c.dy - r * 1.28)
        ..lineTo(c.dx + r * .43, c.dy - r * .86)
        ..close();
      canvas.drawPath(crown, Paint()..shader = LinearGradient(
        colors: const [Color(0xFFFFF0A8), Color(0xFFFFB52E), Color(0xFFB56BFF)],
      ).createShader(Rect.fromCenter(center: c.translate(0, -r), width: r, height: r * .7)));
      canvas.drawPath(crown, Paint()..style = PaintingStyle.stroke
        ..strokeWidth = 1.2..color = const Color(0xFFFFF0A8));
      for (var i = -1; i <= 1; i++) {
        canvas.drawCircle(Offset(c.dx + i * r * .27, c.dy - r * 1.13),
          size.width * .035, Paint()..color = Colors.white);
      }
    } else {
      // The champion frame has a crown and heraldic wings, not a recolored ring.
      canvas.drawCircle(c, r * .92, base);
      final wing = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke * .8
        ..strokeCap = StrokeCap.round..color = colors[1];
      for (var side in [-1.0, 1.0]) {
        final p = Path()
          ..moveTo(c.dx + side * r * .72, c.dy - r * .12)
          ..quadraticBezierTo(c.dx + side * r * 1.24, c.dy - r * .52, c.dx + side * r * 1.18, c.dy + r * .16)
          ..quadraticBezierTo(c.dx + side * r * .98, c.dy + r * .5, c.dx + side * r * .72, c.dy + r * .56);
        canvas.drawPath(p, wing);
        for (var i = 0; i < 3; i++) {
          final x = c.dx + side * r * (0.91 + i * .11);
          canvas.drawLine(Offset(x, c.dy + r * .02), Offset(x + side * r * .08, c.dy + r * (.22 + i * .07)), wing);
        }
      }
      final crown = Path()
        ..moveTo(c.dx - r * .38, c.dy - r * .91)
        ..lineTo(c.dx - r * .30, c.dy - r * 1.25)
        ..lineTo(c.dx, c.dy - r * 1.02)
        ..lineTo(c.dx + r * .30, c.dy - r * 1.25)
        ..lineTo(c.dx + r * .38, c.dy - r * .91)
        ..close();
      canvas.drawPath(crown, Paint()..shader = LinearGradient(colors: [gold, colors[1]]).createShader(
        Rect.fromCenter(center: Offset(c.dx, c.dy - r), width: r, height: r * .5)));
      canvas.drawPath(crown, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = gold);
      canvas.drawCircle(Offset(c.dx, c.dy - r * 1.1), size.width * .035, Paint()..color = Colors.white);
    }
  }

  void _diamond(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * .72, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius * .72, center.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PremiumFramePainter oldDelegate) =>
      oldDelegate.key != key || oldDelegate.colors != colors;
}
