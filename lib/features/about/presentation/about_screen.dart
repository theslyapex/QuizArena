import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  static final Uri _website = Uri.parse('https://alishams.ir');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openWebsite() async {
    try {
      final opened = await launchUrl(
        _website,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('باز کردن وب‌سایت ممکن نشد. دوباره تلاش کن.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('در حال حاضر امکان باز کردن وب‌سایت وجود ندارد.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('درباره ما'),
        leading: IconButton(
          tooltip: 'بازگشت',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 25, 22, 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF49358C), Color(0xFF26234F), Color(0xFF151D35)],
              ),
              border: Border.all(color: const Color(0xFFC5A5FF).withValues(alpha: .28)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7956D8).withValues(alpha: .2),
                  blurRadius: 28,
                  offset: const Offset(0, 13),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(color: Colors.white.withValues(alpha: .15)),
                      ),
                      child: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD978), size: 33),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD978).withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: const Color(0xFFFFD978).withValues(alpha: .25)),
                      ),
                      child: const Text(
                        'بازی، دانش، رقابت',
                        style: TextStyle(color: Color(0xFFFFE6A6), fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'Quiz Arena',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w900, letterSpacing: .3),
                ),
                const SizedBox(height: 9),
                const Text(
                  'هر پرسش، فرصتی برای درخشش',
                  style: TextStyle(color: Color(0xFFE9DFFF), fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                const Text(
                  'کوییز آرنا یک تجربه رقابتی در دنیای پرسش و پاسخ است؛ جایی برای سنجیدن دانسته‌ها، یادگیری موضوعات تازه و رقابت با بازیکنان دیگر. از تمرین و مسابقه‌های رودررو تا چالش‌ها و رقابت‌های گروهی، تلاش می‌کنیم دانش را به تجربه‌ای پویا و سرگرم‌کننده تبدیل کنیم.',
                  style: TextStyle(color: Color(0xFFD8D4E9), fontSize: 12, height: 2),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    _FeaturePill(icon: Icons.bolt_rounded, label: 'رقابت آنلاین'),
                    _FeaturePill(icon: Icons.groups_rounded, label: 'کلن و تیم'),
                    _FeaturePill(icon: Icons.auto_stories_rounded, label: 'دانش و یادگیری'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _InfoPanel(
            icon: Icons.apartment_rounded,
            eyebrow: 'توسعه‌دهنده و صاحب محصول',
            title: 'محصولی از استودیو دیجیتال علی شمس',
            body: 'Quiz Arena از محصولات استودیو دیجیتال علی شمس است؛ یک استودیوی مستقل فعال در حوزه طراحی و توسعه راهکارهای دیجیتال. این استودیو با تمرکز بر ایده‌پردازی، طراحی دقیق و اجرای فنی، محصولات نرم‌افزاری و تجربه‌های دیجیتال را از مرحله شکل‌گیری تا ارائه توسعه می‌دهد.',
            accent: const Color(0xFFC5A5FF),
          ),
          const SizedBox(height: 12),
          _InfoPanel(
            icon: Icons.auto_awesome_rounded,
            eyebrow: 'درباره استودیو',
            title: 'استودیو دیجیتال علی شمس',
            body: 'استودیو دیجیتال علی شمس در زمینه طراحی و توسعه وب‌سایت، اپلیکیشن و بازی اندرویدی، طراحی گرافیک و هویت بصری، تولید موشن‌گرافیک و تیزرهای تبلیغاتی فعالیت می‌کند. هدف استودیو، ساخت محصولاتی کاربردی، خوش‌ساخت و قابل اتکا با توجه به جزئیات تجربه کاربر است.',
            accent: const Color(0xFFFFD978),
          ),
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final pulse = .96 + math.sin(_controller.value * 2 * math.pi) * .025;
              return Transform.scale(scale: pulse, child: child);
            },
            child: GestureDetector(
              onTap: _openWebsite,
              child: Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFE6A6), Color(0xFF9C7BFF), Color(0xFF5BE0D0), Color(0xFFFFE6A6)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF9C7BFF).withValues(alpha: .22),
                      blurRadius: 22,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF33285F), Color(0xFF1B203B)],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD978).withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(Icons.language_rounded, color: Color(0xFFFFD978), size: 25),
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('وب‌سایت استودیو', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900)),
                            SizedBox(height: 4),
                            Text('برای آشنایی بیشتر وارد alishams.ir شو', style: TextStyle(color: Color(0xFFD2CBE8), fontSize: 10)),
                          ],
                        ),
                      ),
                      const Icon(Icons.open_in_new_rounded, color: Color(0xFFFFD978), size: 21),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text(
              'Quiz Arena  •  محصولی از استودیو دیجیتال علی شمس',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.accent,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String body;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: Colors.white.withValues(alpha: .07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent, size: 23),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(eyebrow, style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(body, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 2)),
        ],
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white.withValues(alpha: .1)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFFFFD978), size: 14),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
