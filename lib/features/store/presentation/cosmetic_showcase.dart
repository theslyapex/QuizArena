import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'premium_profile_frame.dart';
import 'shams_badge.dart';

List<Color> cosmeticColorsFor(String key) {
  if (key.contains('shams')) return const [Color(0xFF5AF5FF), Color(0xFF9B5BFF), Color(0xFFFF70D5)];
  if (key.contains('golden')) return const [Color(0xFFFFE08A), Color(0xFFB87924), Color(0xFF553A26)];
  if (key.contains('plasma')) return const [Color(0xFF55E7FF), Color(0xFF5969F5), Color(0xFFFF72D2)];
  if (key.contains('obsidian') || key.contains('crimson')) return const [Color(0xFFFFD36B), Color(0xFFB66A36), Color(0xFF272536)];
  if (key.contains('celestial') || key.contains('aurora') || key.contains('phoenix')) return const [Color(0xFF67E6F5), Color(0xFF8C72F5), Color(0xFFFFD889)];
  if (key.contains('nebula') || key.contains('rift') || key.contains('void')) return const [Color(0xFFB66CFF), Color(0xFF5267E8), Color(0xFF17234A)];
  if (key.contains('eternal') || key.contains('sovereign') || key.contains('royal')) return const [Color(0xFFFFD166), Color(0xFF9A55E8), Color(0xFF34204F)];
  if (key.contains('thunder') || key.contains('united')) return const [Color(0xFF72F2E2), Color(0xFF3B8FE8), Color(0xFF28245A)];
  return const [Color(0xFFFFD36B), Color(0xFF8959E8), Color(0xFF30265A)];
}

Future<void> showCosmeticShowcase(
  BuildContext context, {
  required String itemKey,
  required String slot,
  required String title,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: const Color(0xFF171D30),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: cosmeticColorsFor(itemKey)[0].withValues(alpha: .55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              const Icon(Icons.visibility_rounded, color: Color(0xFFFFD166)),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
            const SizedBox(height: 12),
            CosmeticShowcase(itemKey: itemKey, slot: slot, height: 220, expanded: true),
            const SizedBox(height: 12),
            Text(_lookDescription(slot), textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFB8C0D4), height: 1.8, fontSize: 11)),
            const SizedBox(height: 8),
            const Text('برای افکت ورود، انیمیشن به‌صورت پیوسته پخش می‌شود؛ قاب و پیام نیز با جزئیات واقعی نمایش داده می‌شوند.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF8F9AB2), fontSize: 9, height: 1.7)),
          ],
        ),
      ),
    ),
  );
}

String _lookDescription(String slot) {
  if (slot == 'profile_frame') return 'این قاب با ساختار فلزی، قطعات تزئینی و فرم اختصاصی خودش روی تصویر واقعی پروفایل قرار می‌گیرد.';
  if (slot == 'chat_effect') return 'شکل حباب، لبه‌ها، تزئینات و حرکت نور این پیام با سایر جلوه‌های چت متفاوت است.';
  if (slot == 'entrance_effect' || slot == 'entrance') return 'این پیش‌نمایش، توالی ورود بازیکن به لابی را به‌شکل انیمیشن زنده نمایش می‌دهد.';
  if (slot == 'name_badge') return 'گوی نورانی شمس با هاله‌های نئونی و تپش پیوسته، کنار نام بازیکن در پروفایل، مسابقه، کلن، چت و اعلان‌ها نمایش داده می‌شود.';
  if (slot == 'banner') return 'بنر اختصاصی کلن در سربرگ و کارت‌های معرفی کلن نمایش داده می‌شود.';
  if (slot == 'flag') return 'پرچم اختصاصی کلن در نشان و کارت‌های معرفی آن دیده می‌شود.';
  return 'پیش‌نمایش ظاهر انتخاب‌شده.';
}

class CosmeticShowcase extends StatefulWidget {
  const CosmeticShowcase({
    super.key,
    required this.itemKey,
    required this.slot,
    this.height = 76,
    this.expanded = false,
  });

  final String itemKey;
  final String slot;
  final double height;
  final bool expanded;

  @override
  State<CosmeticShowcase> createState() => _CosmeticShowcaseState();
}

class _CosmeticShowcaseState extends State<CosmeticShowcase> with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (widget.slot == 'entrance_effect' || widget.slot == 'entrance' || widget.slot == 'chat_effect' || widget.slot == 'name_badge') {
      _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = widget.itemKey;
    final slot = widget.slot;
    if (slot == 'profile_frame' || slot == 'member_frame') return _frame(key);
    if (slot == 'chat_effect') return _chat(key);
    if (slot == 'entrance_effect' || slot == 'entrance') return _entrance(key);
    if (slot == 'banner') return _banner(key);
    if (slot == 'flag') return _flag(key);
    if (slot == 'name_badge') return _shams();
    return _banner(key);
  }

  Widget _shams() {
    final size = widget.expanded ? 54.0 : 30.0;
    return SizedBox(height: widget.height, child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
      ShamsBadge(size: size),
      const SizedBox(width: 8),
      const Text('شمس', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, shadows: [Shadow(color: Color(0xFF52EFFF), blurRadius: 12)])),
    ])));
  }

  Widget _frame(String key) {
    final size = widget.expanded ? 166.0 : widget.height * .82;
    return SizedBox(height: widget.height, child: Center(
      child: PremiumProfileFrame(
        frameKey: key,
        size: size,
        child: Container(
          color: const Color(0xFF11182A),
          child: const Center(child: Icon(Icons.person_rounded, color: Colors.white, size: 44)),
        ),
      ),
    ));
  }

  Widget _chat(String key) {
    final colors = cosmeticColorsFor(key);
    final golden = key.contains('golden');
    final plasma = key.contains('plasma');
    final nebula = key.contains('nebula');
    final radius = golden
      ? const BorderRadius.only(topLeft: Radius.circular(7), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22))
      : plasma
        ? const BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(7), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(22))
        : nebula
          ? const BorderRadius.all(Radius.circular(28))
          : const BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(22), bottomLeft: Radius.circular(7), bottomRight: Radius.circular(22));
    final title = golden ? 'مُهر سلطنتی' : plasma ? 'پالس انرژی' : nebula ? 'پیام کهکشانی' : 'فرمان شاهانه';
    return SizedBox(
      height: widget.height,
      child: Center(
        child: AnimatedBuilder(
          animation: _controllerForChat,
          builder: (context, _) {
            final phase = _controllerForChat.value;
            return Container(
              width: widget.expanded ? 290 : 112,
              padding: EdgeInsets.symmetric(horizontal: widget.expanded ? 17 : 9, vertical: widget.expanded ? 14 : 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1 + phase * 1.5, -1),
                  end: Alignment(1 - phase * 1.5, 1),
                  colors: [colors[0].withValues(alpha: .88), colors[1].withValues(alpha: .92), colors[2]],
                ),
                borderRadius: radius,
                border: Border.all(color: golden ? const Color(0xFFFFE7A8) : colors[0], width: golden ? 2 : 1.4),
                boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .35 + .12 * math.sin(phase * math.pi * 2)), blurRadius: 22, spreadRadius: 1)],
              ),
              child: CustomPaint(
                foregroundPainter: _ChatOrnamentPainter(key: key, phase: phase, colors: colors),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(golden ? Icons.verified_rounded : plasma ? Icons.bolt_rounded : nebula ? Icons.auto_awesome_rounded : Icons.workspace_premium_rounded,
                      color: Colors.white, size: widget.expanded ? 17 : 11),
                    const SizedBox(width: 6),
                    Text(title, style: TextStyle(color: Colors.white, fontSize: widget.expanded ? 11 : 7, fontWeight: FontWeight.w900)),
                    const Spacer(),
                    if (widget.expanded) const Text('ویژه', style: TextStyle(color: Colors.white70, fontSize: 9)),
                  ]),
                  SizedBox(height: widget.expanded ? 10 : 5),
                  Text('آماده‌ای برای رقابت؟', style: TextStyle(color: Colors.white, fontSize: widget.expanded ? 16 : 9, fontWeight: FontWeight.w900)),
                  if (widget.expanded) ...[
                    const SizedBox(height: 5),
                    Text(golden ? 'با شکوه و مُهر طلایی' : plasma ? 'با رگه‌های انرژی و نور' : nebula ? 'با ذرات و مدارهای ستاره‌ای' : 'با نشان و حاشیه سلطنتی',
                      style: const TextStyle(color: Color.fromRGBO(255, 255, 255, .82), fontSize: 10)),
                  ],
                ]),
              ),
            );
          },
        ),
      ),
    );
  }

  Animation<double> get _controllerForChat => _controller ?? const AlwaysStoppedAnimation<double>(0);

  Widget _entrance(String key) {
    final colors = cosmeticColorsFor(key);
    final thunder = key.contains('thunder');
    final rift = key.contains('rift');
    final celestial = key.contains('celestial');
    final title = thunder ? 'ورود صاعقه‌ای' : rift ? 'دروازه بُعد' : celestial ? 'فرود آسمانی' : 'ورود امپراتور';
    final icon = thunder ? Icons.bolt_rounded : rift ? Icons.blur_on_rounded : celestial ? Icons.flight_takeoff_rounded : Icons.workspace_premium_rounded;
    final Animation<double> controller = _controller ?? const AlwaysStoppedAnimation<double>(0);
    return SizedBox(
      height: widget.height,
      child: Center(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final phase = controller.value;
            return Container(
              width: widget.expanded ? 310 : 116,
              height: widget.expanded ? 178 : widget.height * .88,
              decoration: BoxDecoration(
                color: const Color(0xFF080E1D),
                borderRadius: BorderRadius.circular(widget.expanded ? 24 : 15),
                border: Border.all(color: colors[0].withValues(alpha: .8), width: 1.4),
                boxShadow: [BoxShadow(color: colors[1].withValues(alpha: .24 + .18 * math.sin(phase * math.pi * 2)), blurRadius: 24)],
              ),
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(child: CustomPaint(painter: _EntrancePainter(key: key, phase: phase, colors: colors))),
                Transform.translate(
                  offset: Offset(0, celestial ? -math.sin(phase * math.pi * 2) * (widget.expanded ? 20 : 6) : 0),
                  child: Transform.scale(
                    scale: rift ? .78 + .22 * math.sin(phase * math.pi).abs() : .92 + .08 * math.sin(phase * math.pi * 2),
                    child: Container(
                      width: widget.expanded ? 66 : 31,
                      height: widget.expanded ? 66 : 31,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: colors),
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .85), blurRadius: 24, spreadRadius: 2)],
                      ),
                      child: Icon(icon, color: Colors.white, size: widget.expanded ? 35 : 17),
                    ),
                  ),
                ),
                Positioned(
                  bottom: widget.expanded ? 14 : 5,
                  child: Text(title, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: widget.expanded ? 12 : 7)),
                ),
                if (widget.expanded)
                  Positioned(top: 12, child: Text('پیش‌نمایش انیمیشنی', style: TextStyle(color: colors[0], fontSize: 9, fontWeight: FontWeight.w800))),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _banner(String key) {
    final colors = cosmeticColorsFor(key);
    return SizedBox(height: widget.height, child: Center(child: Container(
      height: widget.height * .78, width: widget.expanded ? 285 : 112,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(18), right: Radius.circular(7)),
        gradient: LinearGradient(colors: colors),
        border: Border.all(color: colors[0].withValues(alpha: .9), width: 1.5),
        boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .28), blurRadius: 15)],
      ),
      child: Row(children: [
        Icon(Icons.shield_rounded, color: Colors.white.withValues(alpha: .95), size: widget.height * .35),
        const SizedBox(width: 8),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(key.contains('crimson') ? 'سلسله سرخ' : key.contains('void') ? 'امپراتوری خلأ' : 'فرمانروایی آسمانی',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontSize: widget.expanded ? 14 : 9, fontWeight: FontWeight.w900)),
          Text('ARENA CLAN', style: TextStyle(color: Colors.white70, fontSize: widget.expanded ? 8 : 6, letterSpacing: 1.1)),
        ])),
      ]),
    )));
  }

  Widget _flag(String key) {
    final colors = cosmeticColorsFor(key);
    return SizedBox(height: widget.height, child: Center(child: SizedBox(
      width: widget.expanded ? 190 : 100, height: widget.height * .82,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 4, decoration: BoxDecoration(color: const Color(0xFFC9D2E5), borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 4),
        Expanded(child: Align(alignment: Alignment.centerLeft, child: ClipPath(
          clipper: _PennantClipper(),
          child: Container(height: widget.height * .62,
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors), boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .4), blurRadius: 12)]),
            child: Center(child: Icon(key.contains('lion') ? Icons.pets_rounded : Icons.local_fire_department_rounded,
              color: Colors.white, size: widget.height * .30)),
          ),
        ))),
      ]),
    )));
  }
}

class _ChatOrnamentPainter extends CustomPainter {
  const _ChatOrnamentPainter({required this.key, required this.phase, required this.colors});
  final String key;
  final double phase;
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.3..color = Colors.white.withValues(alpha: .48);
    if (key.contains('golden')) {
      final path = Path()..moveTo(8, 8)..lineTo(8, size.height - 8)..lineTo(size.width - 8, size.height - 8);
      canvas.drawPath(path, p);
      canvas.drawCircle(Offset(size.width - 12, 12), 3.5, Paint()..color = const Color(0xFFFFE7A8));
      canvas.drawLine(Offset(size.width - 27, 8), Offset(size.width - 13, 8), p);
    } else if (key.contains('plasma')) {
      final y = size.height * (.22 + .12 * math.sin(phase * math.pi * 2));
      final path = Path()..moveTo(12, y)..lineTo(size.width * .32, y + 5)..lineTo(size.width * .47, y - 3)..lineTo(size.width * .73, y + 4)..lineTo(size.width - 12, y - 2);
      canvas.drawPath(path, p..color = Colors.white.withValues(alpha: .75)..strokeWidth = 1.7);
    } else if (key.contains('nebula')) {
      for (var i = 0; i < 7; i++) {
        final x = (i * 37.0 + phase * size.width) % size.width;
        final y = 8.0 + (i % 3) * 7.0;
        canvas.drawCircle(Offset(x, y), i.isEven ? 1.7 : 1, Paint()..color = colors[i % colors.length].withValues(alpha: .9));
      }
      canvas.drawArc(Rect.fromLTWH(8, 5, size.width - 16, size.height - 10), math.pi, math.pi * .8, false, p);
    } else {
      final rect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)), p);
      canvas.drawCircle(Offset(size.width - 16, 16), 3.5, Paint()..color = const Color(0xFFFFE7A8));
    }
  }
  @override
  bool shouldRepaint(covariant _ChatOrnamentPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.key != key;
}

class _EntrancePainter extends CustomPainter {
  const _EntrancePainter({required this.key, required this.phase, required this.colors});
  final String key;
  final double phase;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * .34;
    final pulse = .78 + .22 * math.sin(phase * math.pi * 2);
    if (key.contains('rift')) {
      for (var i = 0; i < 4; i++) {
        final rr = r * (.58 + ((phase + i * .23) % 1) * .75);
        canvas.drawOval(Rect.fromCenter(center: c, width: rr * 1.45, height: rr * .62),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2 - i * .3..color = colors[i % colors.length].withValues(alpha: .72));
      }
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6 + phase * math.pi * 2;
        final p = c + Offset(math.cos(a) * r * 1.25, math.sin(a) * r * .52);
        canvas.drawCircle(p, 1.8, Paint()..color = colors[i % colors.length]);
      }
    } else if (key.contains('thunder')) {
      for (var i = 0; i < 4; i++) {
        final a = i * math.pi / 2 + phase * .8;
        final start = c + Offset(math.cos(a) * r * .35, math.sin(a) * r * .35);
        final end = c + Offset(math.cos(a) * r * (1.55 * pulse), math.sin(a) * r * (1.55 * pulse));
        final path = Path()..moveTo(start.dx, start.dy);
        final mid = Offset((start.dx + end.dx) / 2 + math.sin(a * 3) * 8, (start.dy + end.dy) / 2);
        path..lineTo(mid.dx, mid.dy)..lineTo(end.dx, end.dy);
        canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.8..strokeCap = StrokeCap.round..color = colors[0].withValues(alpha: .8));
      }
      canvas.drawCircle(c, r * pulse, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = Colors.white.withValues(alpha: .6));
    } else if (key.contains('celestial')) {
      final y = size.height * (.18 + .62 * ((phase + .22) % 1));
      final star = Offset(size.width * .5, y);
      canvas.drawCircle(star, 7, Paint()..color = colors[2].withValues(alpha: .85));
      canvas.drawLine(star.translate(0, 9), star.translate(0, 30), Paint()..strokeWidth = 3..color = colors[0].withValues(alpha: .45));
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        canvas.drawLine(c, c + Offset(math.cos(a) * r * pulse, math.sin(a) * r * pulse),
          Paint()..strokeWidth = 1.5..color = colors[i % colors.length].withValues(alpha: .35));
      }
    } else {
      for (var i = 0; i < 18; i++) {
        final a = i * math.pi / 9;
        final start = c + Offset(math.cos(a) * r * .7, math.sin(a) * r * .7);
        final end = c + Offset(math.cos(a) * r * (1.35 + .18 * pulse), math.sin(a) * r * (1.35 + .18 * pulse));
        canvas.drawLine(start, end, Paint()..strokeWidth = (i % 3 == 0 ? 2.4 : 1.1)..color = colors[i % colors.length].withValues(alpha: .62));
      }
      final crown = Path()..moveTo(c.dx - 13, c.dy - r * 1.15)..lineTo(c.dx - 8, c.dy - r * 1.55)
        ..lineTo(c.dx, c.dy - r * 1.25)..lineTo(c.dx + 8, c.dy - r * 1.55)
        ..lineTo(c.dx + 13, c.dy - r * 1.15)..close();
      canvas.drawPath(crown, Paint()..color = colors[0]);
    }
  }

  @override
  bool shouldRepaint(covariant _EntrancePainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.key != key;
}

class _PennantClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()..moveTo(0, 0)..lineTo(size.width, 0)
    ..lineTo(size.width * .78, size.height * .5)..lineTo(size.width, size.height)
    ..lineTo(0, size.height)..close();
  @override
  bool shouldReclip(covariant _PennantClipper oldClipper) => false;
}
