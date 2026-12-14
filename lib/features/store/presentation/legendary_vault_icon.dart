import 'package:flutter/material.dart';

/// Shared emblem for the Legendary Vault entry points.
class LegendaryVaultIcon extends StatelessWidget {
  const LegendaryVaultIcon({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = size * .27;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6D4BB0), Color(0xFF30265F), Color(0xFF171D32)],
        ),
        border: Border.all(color: const Color(0xFFFFD978).withValues(alpha: .78), width: 1.15),
        boxShadow: [
          BoxShadow(color: const Color(0xFF9B78F2).withValues(alpha: .22), blurRadius: size * .34, spreadRadius: 1),
          BoxShadow(color: const Color(0xFFFFC857).withValues(alpha: .12), blurRadius: size * .2),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.shield_rounded, size: size * .69, color: const Color(0xFFFFD978)),
          Positioned(
            top: size * .19,
            child: Icon(Icons.diamond_rounded, size: size * .37, color: const Color(0xFFBDF4FF)),
          ),
          Positioned(
            bottom: size * .12,
            child: Container(
              width: size * .28,
              height: size * .045,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE6A0),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: const Color(0xFFFFD978).withValues(alpha: .75), blurRadius: size * .12)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
