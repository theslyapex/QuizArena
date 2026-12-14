import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class StartupSplash extends StatefulWidget {
  const StartupSplash({super.key, required this.child});

  final Widget child;

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Color(0xFF080B13),
      systemNavigationBarColor: Color(0xFF080B13),
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _finished = true);
      }
    });
    // Start the full splash duration only after Flutter has rendered its
    // first frame, so slow engine startup cannot consume the animation time
    // behind Android's native launch screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_controller.isAnimating && !_finished) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end,
      {Curve curve = Curves.easeOutCubic}) {
    return CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, end, curve: curve),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return widget.child;

    final logoIn = _interval(0.02, 0.34);
    final separation = _interval(0.28, 0.62, curve: Curves.easeInOutCubic);
    final titleIn = _interval(0.48, 0.78);
    final creditIn = _interval(0.68, 0.91);
    final fadeOut = _interval(0.91, 1, curve: Curves.easeIn);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final split = separation.value;
        final logoOpacity = logoIn.value;
        final titleOpacity = titleIn.value;
        final creditOpacity = creditIn.value;
        final fade = 1 - fadeOut.value;
        final double logoWidth = math.min(size.width * 0.56, 214.0).toDouble();
        final logoHeight = logoWidth;

        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF070A11)),
            widget.child,
            IgnorePointer(
              child: Opacity(
                opacity: fade,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.12),
                      radius: 1.08,
                      colors: [
                        Color(0xFF182238),
                        Color(0xFF0D1422),
                        Color(0xFF070A11),
                      ],
                      stops: [0, 0.52, 1],
                    ),
                  ),
                  child: SafeArea(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: logoWidth + 76,
                            height: logoHeight + 20,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: logoWidth * 0.76,
                                  height: logoWidth * 0.76,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF65C8FF)
                                            .withValues(alpha: 0.20 * logoOpacity),
                                        blurRadius: 62,
                                        spreadRadius: 8,
                                      ),
                                      BoxShadow(
                                        color: const Color(0xFFB88CFF)
                                            .withValues(alpha: 0.12 * logoOpacity),
                                        blurRadius: 90,
                                        spreadRadius: 12,
                                      ),
                                    ],
                                  ),
                                ),
                                Opacity(
                                  opacity: logoOpacity,
                                  child: Transform.scale(
                                    scale: 0.78 + (0.22 * logoIn.value),
                                    child: SizedBox(
                                      width: logoWidth,
                                      height: logoHeight,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Transform.translate(
                                            offset: Offset(-30 * split, 0),
                                            child: _logoHalf(
                                              alignment: Alignment.centerLeft,
                                              width: logoWidth / 2,
                                              height: logoHeight,
                                            ),
                                          ),
                                          Transform.translate(
                                            offset: Offset(30 * split, 0),
                                            child: _logoHalf(
                                              alignment: Alignment.centerRight,
                                              width: logoWidth / 2,
                                              height: logoHeight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 17),
                          Opacity(
                            opacity: titleOpacity,
                            child: Transform.translate(
                              offset: Offset(0, 15 * (1 - titleIn.value)),
                              child: const Text(
                                'Quiz Arena',
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  fontFamily: 'Estedad',
                                  fontSize: 30,
                                  height: 1.15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                  color: Color(0xFFF4F7FF),
                                  shadows: [
                                    Shadow(
                                      color: Color(0x8855BFFF),
                                      blurRadius: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 13),
                          Opacity(
                            opacity: creditOpacity,
                            child: Transform.translate(
                              offset: Offset(0, 7 * (1 - creditIn.value)),
                              child: const Text(
                                'Powered by Alishams.ir',
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  fontFamily: 'Estedad',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 1.15,
                                  color: Color(0xFF9AA9C1),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 26),
                          Opacity(
                            opacity: creditOpacity * 0.75,
                            child: Container(
                              width: 42,
                              height: 2,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF4BBEFF),
                                    Color(0xFFB78AFF),
                                  ],
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x6657BFFF),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _logoHalf({
    required Alignment alignment,
    required double width,
    required double height,
  }) {
    return ClipRect(
      child: Align(
        alignment: alignment,
        widthFactor: 0.5,
        heightFactor: 1,
        child: Image.asset(
          'assets/images/quiz_arena_splash.png',
          width: width * 2,
          height: height,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}
