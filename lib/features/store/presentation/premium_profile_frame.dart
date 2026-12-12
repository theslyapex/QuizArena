import 'package:flutter/material.dart';

class PremiumProfileFrame extends StatelessWidget {
  const PremiumProfileFrame({super.key, required this.frameKey, required this.size, required this.child});
  final String? frameKey;
  final double size;
  final Widget child;

  List<Color> get _colors {
    final key = frameKey ?? '';
    if (key.contains('season_champion')) return const [Color(0xFFFFE08A), Color(0xFFFFB52E), Color(0xFF8A4BDA)];
    if (key.contains('obsidian')) return const [Color(0xFF171923), Color(0xFFFFC857), Color(0xFF6D5A36)];
    if (key.contains('celestial') || key.contains('aurora')) return const [Color(0xFF38BFEA), Color(0xFF9B83FF), Color(0xFFFFD978)];
    if (key.contains('nebula')) return const [Color(0xFF6B43B8), Color(0xFF2B8FC4), Color(0xFFE6A7FF)];
    if (key.contains('eternal')) return const [Color(0xFFFFD36B), Color(0xFF8C5AE8), Color(0xFF2C2456)];
    return const [Color(0xFF6B43B8), Color(0xFFFFC857), Color(0xFF38BFEA)];
  }

  @override
  Widget build(BuildContext context) {
    if (frameKey == null || frameKey!.isEmpty) return SizedBox(width: size, height: size, child: child);
    final thickness = size * .055;
    return Container(
      width: size, height: size, padding: EdgeInsets.all(thickness),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(colors: [..._colors, _colors.first]),
        boxShadow: [BoxShadow(color: _colors.first.withValues(alpha: .28), blurRadius: size * .18, spreadRadius: 1)],
      ),
      child: Container(
        padding: EdgeInsets.all(thickness * .55),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF151525)),
        child: ClipOval(child: child),
      ),
    );
  }
}
