import 'dart:math' as math;
import 'package:flutter/material.dart';

class ShamsBadge extends StatefulWidget {
  const ShamsBadge({super.key, this.size = 17, this.enabled = true});
  final double size;
  final bool enabled;

  @override
  State<ShamsBadge> createState() => _ShamsBadgeState();
}

class _ShamsBadgeState extends State<ShamsBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    final d = widget.size;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.easeInOutSine.transform(_pulse.value);
        final glow = .28 + t * .58;
        return SizedBox(
          width: d * 1.8,
          height: d * 1.8,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: d * 1.65,
              height: d * 1.65,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: const Color(0xFF42EFFF).withValues(alpha: glow), blurRadius: d * (.7 + t), spreadRadius: d * .08),
                  BoxShadow(color: const Color(0xFFB44DFF).withValues(alpha: glow * .72), blurRadius: d * 1.25, spreadRadius: d * .05),
                ],
              ),
            ),
            Transform.rotate(
              angle: t * math.pi * 2,
              child: Container(
                width: d * 1.28,
                height: d * 1.28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF70F5FF).withValues(alpha: .45 + t * .5), width: d * .075),
                  gradient: const SweepGradient(colors: [Color(0xFF5AF5FF), Color(0xFF9B5BFF), Color(0xFFFF70D5), Color(0xFF5AF5FF)]),
                ),
              ),
            ),
            Container(
              width: d * .82,
              height: d * .82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  center: Alignment(-.28, -.32),
                  radius: .9,
                  colors: [Color(0xFFFFFFFF), Color(0xFFB9FFFF), Color(0xFF4ADFFF), Color(0xFF754BFF)],
                  stops: [0, .22, .62, 1],
                ),
                boxShadow: [BoxShadow(color: const Color(0xFF8BF9FF).withValues(alpha: .8), blurRadius: d * .5)],
              ),
            ),
            Container(
              width: d * .24,
              height: d * .24,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            ),
          ]),
        );
      },
    );
  }
}

class ShamsName extends StatelessWidget {
  const ShamsName({
    super.key,
    required this.name,
    required this.equipped,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });
  final String name;
  final bool equipped;
  final TextStyle? style;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: Text(name, maxLines: maxLines, overflow: overflow, style: style)),
      if (equipped) ...[
        const SizedBox(width: 5),
        const ShamsBadge(size: 13),
      ],
    ],
  );
}
