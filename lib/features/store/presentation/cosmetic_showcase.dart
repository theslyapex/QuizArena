import 'dart:math' as math;
import 'package:flutter/material.dart';

const _ink = Color(0xFF101629);

List<Color> cosmeticColorsFor(String key) => _lookColors(key);

List<Color> _lookColors(String key) {
  if (key.contains('golden')) return const [Color(0xFFFFE08A), Color(0xFFB87924), Color(0xFF553A26)];
  if (key.contains('plasma')) return const [Color(0xFF55E7FF), Color(0xFF5969F5), Color(0xFFFF72D2)];
  if (key.contains('obsidian') || key.contains('crimson')) {
    return const [Color(0xFFFFD36B), Color(0xFFB66A36), Color(0xFF272536)];
  }
  if (key.contains('celestial') || key.contains('aurora') || key.contains('phoenix')) {
    return const [Color(0xFF67E6F5), Color(0xFF8C72F5), Color(0xFFFFD889)];
  }
  if (key.contains('nebula') || key.contains('rift') || key.contains('void')) {
    return const [Color(0xFFB66CFF), Color(0xFF5267E8), Color(0xFF17234A)];
  }
  if (key.contains('eternal') || key.contains('sovereign') || key.contains('royal')) {
    return const [Color(0xFFFFD166), Color(0xFF9A55E8), Color(0xFF34204F)];
  }
  if (key.contains('thunder') || key.contains('united')) {
    return const [Color(0xFF72F2E2), Color(0xFF3B8FE8), Color(0xFF28245A)];
  }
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: _lookColors(itemKey)[0].withValues(alpha: .55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              const Icon(Icons.visibility_rounded, color: Color(0xFFFFD166)),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(
                fontWeight: FontWeight.w900, fontSize: 16))),
              IconButton(onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded)),
            ]),
            const SizedBox(height: 12),
            CosmeticShowcase(itemKey: itemKey, slot: slot, height: 190, expanded: true),
            const SizedBox(height: 12),
            Text(_lookDescription(itemKey, slot), textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFB8C0D4), height: 1.8, fontSize: 11)),
            const SizedBox(height: 10),
            const Text('پیش‌نمایش نمایشی است و پیش از خرید می‌توانی ظاهر را بررسی کنی.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF7F8AA6), fontSize: 9)),
          ],
        ),
      ),
    ),
  );
}

String _lookDescription(String key, String slot) {
  if (slot == 'profile_frame' || slot == 'member_frame') {
    return 'جزئیات حلقه، لایه‌های فلزی و هاله نور این قاب در نمای پروفایل و کنار نام بازیکن دیده می‌شود.';
  }
  if (slot == 'chat_effect') {
    return 'این نمونه، حباب پیام را با رنگ، درخشش و حرکت مخصوص همین جلوه نمایش می‌دهد.';
  }
  if (slot == 'entrance_effect' || slot == 'entrance') {
    return 'این صحنه نمونه ورود بازیکن به لابی مسابقه است؛ افکت انتخابی با همین هویت بصری نمایش داده می‌شود.';
  }
  if (slot == 'banner') return 'بنر اختصاصی کلن در سربرگ و کارت‌های معرفی کلن نمایش داده می‌شود.';
  if (slot == 'flag') return 'پرچم اختصاصی کلن در نشان و کارت‌های معرفی آن دیده می‌شود.';
  return 'پیش‌نمایش ظاهر انتخاب‌شده.';
}

class CosmeticShowcase extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final colors = _lookColors(itemKey);
    if (slot == 'profile_frame' || slot == 'member_frame') {
      return _frame(colors, height);
    }
    if (slot == 'chat_effect') return _chat(colors, height);
    if (slot == 'entrance_effect' || slot == 'entrance') return _entrance(colors, height);
    if (slot == 'banner') return _banner(colors, height);
    if (slot == 'flag') return _flag(colors, height);
    return _banner(colors, height);
  }

  Widget _frame(List<Color> colors, double h) {
    final size = h * .82;
    final key = itemKey;
    final isObsidian = key.contains('obsidian');
    final isCelestial = key.contains('celestial');
    final isNebula = key.contains('nebula') || key.contains('royal');
    final isAurora = key.contains('aurora');
    final isChampion = key.contains('eternal') || key.contains('champion') || key.contains('sovereign');
    final clanSigil = key.contains('sigil');
    final emblem = isObsidian ? Icons.shield_rounded
      : isCelestial ? Icons.auto_awesome_rounded
      : isNebula ? Icons.blur_on_rounded
      : isAurora ? Icons.wb_twilight_rounded
      : clanSigil ? Icons.military_tech_rounded
      : Icons.workspace_premium_rounded;
    return SizedBox(height: h, child: Center(
      child: SizedBox(width: size, height: size,
        child: Stack(alignment: Alignment.center, children: [
          if (isNebula)
            Container(width: size * .96, height: size * .96,
              decoration: BoxDecoration(shape: BoxShape.circle,
                border: Border.all(color: colors[1].withValues(alpha: .85), width: size * .075))),
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: SweepGradient(startAngle: isAurora ? 1.2 : 0,
                colors: [...colors, colors.first, ...colors.reversed]),
              boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .48), blurRadius: h * .18)]),
          ),
          Padding(padding: EdgeInsets.all(size * .085), child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle,
              border: Border.all(color: isObsidian || isChampion
                ? const Color(0xFFFFE6A0) : Colors.white.withValues(alpha: .8),
                width: isChampion ? 2.4 : 1.3),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [const Color(0xFF292342), const Color(0xFF080D1A)])),
            child: Stack(alignment: Alignment.center, children: [
              if (isNebula || isAurora)
                Container(width: size * .48, height: size * .48,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                    border: Border.all(color: colors[0].withValues(alpha: .42), width: 1.2))),
              Icon(Icons.person_rounded, color: Colors.white, size: size * .42),
              Positioned(bottom: size * .08, child: Container(width: size * .32, height: 2,
                decoration: BoxDecoration(color: colors[0], borderRadius: BorderRadius.circular(4)))),
            ]),
          )),
          if (isObsidian || isChampion)
            Positioned(top: -1, child: Icon(emblem,
              color: const Color(0xFFFFE08A), size: size * .25)),
          if (isCelestial || isAurora)
            Positioned(top: size * .10, right: size * .05,
              child: Icon(emblem, color: colors[0], size: size * .18)),
          if (isNebula)
            Positioned(bottom: size * .06, left: size * .12,
              child: Icon(Icons.star_rounded, color: colors[2], size: size * .16)),
          if (clanSigil)
            Positioned(top: size * .08, child: Icon(emblem, color: colors[0], size: size * .18)),
          if (isChampion)
            Positioned(bottom: size * .04, right: size * .12,
              child: Icon(Icons.diamond_rounded, color: const Color(0xFFFFD166), size: size * .16)),
          if (isAurora)
            Positioned(bottom: size * .03, right: size * .12,
              child: Icon(Icons.star_rounded, color: colors[1], size: size * .16)),
        ]),
      ),
    ));
  }

  Widget _chat(List<Color> colors, double h) {
    return SizedBox(height: h, child: Center(child: Container(
      width: expanded ? 260 : 110,
      padding: EdgeInsets.symmetric(horizontal: expanded ? 15 : 9, vertical: expanded ? 12 : 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [colors[0].withValues(alpha: .9), colors[1].withValues(alpha: .78)]),
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(17),
          topRight: Radius.circular(17), bottomLeft: Radius.circular(5), bottomRight: Radius.circular(17)),
        border: Border.all(color: Colors.white.withValues(alpha: .65)),
        boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .38), blurRadius: 18)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: Colors.white,
            shape: BoxShape.circle, boxShadow: [BoxShadow(color: colors[0], blurRadius: 6)])),
          const SizedBox(width: 6),
          Text(itemKey.contains('golden') ? 'پیام سلطنتی' : itemKey.contains('plasma') ? 'پیام پلاسما' :
            itemKey.contains('nebula') ? 'پیام سحابی' : 'پیام شاهانه',
            style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: expanded ? 10 : 7,
              fontWeight: FontWeight.w900)),
        ]),
        SizedBox(height: expanded ? 7 : 4),
        Text('آماده‌ای برای رقابت؟', style: TextStyle(color: Colors.white,
          fontSize: expanded ? 14 : 9, fontWeight: FontWeight.w900)),
        if (expanded) const Text('جلوه اختصاصی پیام در گفتگو',
          style: TextStyle(color: Colors.white70, fontSize: 10)),
      ]),
    )));
  }

  Widget _entrance(List<Color> colors, double h) {
    final title = itemKey.contains('thunder') ? 'ورود صاعقه‌ای' :
      itemKey.contains('rift') ? 'دروازه بُعد' :
      itemKey.contains('celestial') ? 'فرود آسمانی' :
      itemKey.contains('united') ? 'ورود متحد' : 'ورود امپراتور';
    final icon = itemKey.contains('thunder') ? Icons.bolt_rounded :
      itemKey.contains('rift') ? Icons.blur_on_rounded :
      itemKey.contains('celestial') ? Icons.flight_takeoff_rounded :
      itemKey.contains('united') ? Icons.groups_rounded : Icons.workspace_premium_rounded;
    return SizedBox(height: h, child: Center(child: TweenAnimationBuilder<double>(
      tween: Tween(begin: .72, end: 1),
      duration: const Duration(milliseconds: 850),
      curve: Curves.elasticOut,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        height: h * .86, width: expanded ? 285 : 116,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: RadialGradient(colors: [colors[0].withValues(alpha: .52), _ink, const Color(0xFF080D1A)]),
          border: Border.all(color: colors[0].withValues(alpha: .8)),
          boxShadow: [BoxShadow(color: colors[1].withValues(alpha: .4), blurRadius: 22)],
        ),
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CustomPaint(painter: _RaysPainter(colors: colors))),
          Container(width: h * .36, height: h * .36,
            decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: LinearGradient(colors: colors),
              border: Border.all(color: Colors.white.withValues(alpha: .75), width: 1.5),
              boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .85), blurRadius: 24)]),
            child: Icon(icon, color: Colors.white, size: h * .22)),
          Positioned(bottom: 7, child: Text(title,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: expanded ? 11 : 8))),
        ]),
      ),
    )));
  }

  Widget _banner(List<Color> colors, double h) {
    return SizedBox(height: h, child: Center(child: Container(
      height: h * .78, width: expanded ? 285 : 112,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(18), right: Radius.circular(7)),
        gradient: LinearGradient(colors: colors),
        border: Border.all(color: colors[0].withValues(alpha: .9), width: 1.5),
        boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .28), blurRadius: 15)],
      ),
      child: Row(children: [
        Icon(Icons.shield_rounded, color: Colors.white.withValues(alpha: .95), size: h * .35),
        const SizedBox(width: 8),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(itemKey.contains('crimson') ? 'سلسله سرخ' : itemKey.contains('void') ? 'امپراتوری خلأ' : 'فرمانروایی آسمانی',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: expanded ? 14 : 9, fontWeight: FontWeight.w900)),
            Text('[ ARENA CLAN ]', style: TextStyle(color: Colors.white70, fontSize: expanded ? 8 : 6,
              letterSpacing: 1.1)),
          ])),
      ]),
    )));
  }

  Widget _flag(List<Color> colors, double h) {
    return SizedBox(height: h, child: Center(child: SizedBox(
      width: expanded ? 190 : 100, height: h * .82,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 4, decoration: BoxDecoration(color: const Color(0xFFC9D2E5),
          borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 4),
        Expanded(child: Align(alignment: Alignment.centerLeft, child: ClipPath(
          clipper: _PennantClipper(),
          child: Container(height: h * .62,
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors),
              boxShadow: [BoxShadow(color: colors[0].withValues(alpha: .4), blurRadius: 12)]),
            child: Center(child: Icon(itemKey.contains('lion') ? Icons.pets_rounded : Icons.local_fire_department_rounded,
              color: Colors.white, size: h * .30)),
          ),
        ))),
      ]),
    )));
  }
}

class _RaysPainter extends CustomPainter {
  const _RaysPainter({required this.colors});
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < 16; i++) {
      final angle = i * math.pi / 8;
      final paint = Paint()..color = colors[i % colors.length].withValues(alpha: .32)
        ..strokeWidth = i.isEven ? 1.8 : 1;
      final start = center + Offset(math.cos(angle) * size.width * .19, math.sin(angle) * size.height * .19);
      final end = center + Offset(math.cos(angle) * size.width * .47, math.sin(angle) * size.height * .42);
      canvas.drawLine(start, end, paint);
    }
  }
  @override
  bool shouldRepaint(covariant _RaysPainter oldDelegate) => oldDelegate.colors != colors;
}

class _PennantClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()..moveTo(0, 0)..lineTo(size.width, 0)
    ..lineTo(size.width * .78, size.height * .5)..lineTo(size.width, size.height)
    ..lineTo(0, size.height)..close();
  @override
  bool shouldReclip(covariant _PennantClipper oldClipper) => false;
}
