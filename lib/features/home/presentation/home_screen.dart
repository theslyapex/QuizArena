// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _wallet;
  bool _isLoading = true;
  bool _isQuestionAdmin = false;
  String? _error;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _client
            .from('profiles')
            .select('username, display_name, avatar_path, xp, level')
            .eq('user_id', user.id)
            .maybeSingle(),
        _client
            .from('wallets')
            .select('coins, gems')
            .eq('user_id', user.id)
            .maybeSingle(),
      ]);

      var isQuestionAdmin = false;
      try {
        isQuestionAdmin = await _client.rpc('has_question_admin_access') as bool;
      } catch (_) {
        // Admin visibility must never block normal player account loading.
      }
      if (!mounted) return;
      setState(() {
        _profile = results[0];
        _wallet = results[1];
        _isQuestionAdmin = isQuestionAdmin;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت اطلاعات حساب انجام نشد. اتصال اینترنت را بررسی کن.';
        _isLoading = false;
      });
    }
  }

  String _digits(Object? value) {
    final raw = value?.toString() ?? '۰';
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return raw.split('').map((char) {
      final index = latin.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final wallet = _wallet;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('میدان رقابت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
            SizedBox(height: 2),
            Text('دانشت را به رخ بکش', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'منوی اصلی',
            onPressed: () async {
              await context.push('/menu');
              if (mounted) await _loadAccount();
            },
            icon: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.menu_rounded, size: 23),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _loadAccount,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
            children: [
              if (_isLoading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                _AccountError(message: _error!, onRetry: _loadAccount)
              else if (profile == null || wallet == null)
                _AccountMissing(onRetry: _loadAccount)
              else ...[
                _PlayerCard(
                  displayName: profile['display_name']?.toString() ?? 'بازیکن',
                  username: profile['username']?.toString() ?? '',
                  avatarUrl: (profile['avatar_path']?.toString().isNotEmpty ?? false)
                      ? (profile['avatar_path'].toString().startsWith('http')
                          ? profile['avatar_path'].toString()
                          : _client.storage.from('avatars').getPublicUrl(profile['avatar_path'].toString()))
                      : null,
                  level: _digits(profile['level'] ?? 1),
                  xp: _digits(profile['xp'] ?? 0),
                ),
                const SizedBox(height: 12),
                _WalletStrip(coins: _digits(wallet['coins'] ?? 0), gems: _digits(wallet['gems'] ?? 0)),
              ],
              const SizedBox(height: 24),
              _ArenaHero(onTap: () => context.push('/quick-matchmaking')),
              const SizedBox(height: 27),
              const _SectionHeader(title: 'حالت‌های بازی', subtitle: 'رقابتت را به سبک خودت انتخاب کن'),
              const SizedBox(height: 13),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.sports_esports_rounded, title: 'دعوت دوستان', subtitle: 'دوئل اختصاصی', color: const Color(0xFFFFC857), onTap: () => context.push('/social'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.groups_rounded, title: 'نبرد گروهی', subtitle: '۳ تا ۸ بازیکن', color: const Color(0xFF25C6A0), onTap: () => context.push('/battle'))),
              ]),
              const SizedBox(height: 11),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.hourglass_bottom_rounded, title: 'چالش هم‌زمان‌نشده', subtitle: 'هر زمان که خواستی', color: const Color(0xFFFFA64D), onTap: () => context.push('/async-challenges'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.auto_awesome_rounded, title: 'تمرین آزاد', subtitle: 'بدون ریسک رتبه', color: const Color(0xFF63C9F2), onTap: () => context.push('/free-practice'))),
              ]),
              const SizedBox(height: 11),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.emoji_events_rounded, title: 'فصل و لیگ', subtitle: 'جدول قهرمانان', color: const Color(0xFFB69CFF), onTap: () => context.push('/season-league'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.storefront_rounded, title: 'فروشگاه', subtitle: 'سکه و آیتم ویژه', color: const Color(0xFFFFC857), onTap: () => context.push('/store'))),
              ]),
              const SizedBox(height: 26),
              const _SectionHeader(title: 'مأموریت و پیشرفت', subtitle: 'هر روز بازی کن، جایزه بگیر'),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.task_alt_rounded,
                title: 'مأموریت‌ها و دستاوردها',
                subtitle: 'پاداش روزانه، چالش‌های هفتگی و افتخارات دائمی',
                color: const Color(0xFFB69CFF),
                onTap: () => context.push('/missions'),
              ),
              const SizedBox(height: 10),
              _ModeTile(
                icon: Icons.military_tech_rounded,
                title: 'سطح و پیشرفت بازیکن',
                subtitle: 'XP، ارتقای سطح، جوایز و تاریخچه پیشرفت',
                color: const Color(0xFFFFC857),
                onTap: () => context.push('/progression'),
              ),
              if (_isQuestionAdmin) ...[
                const SizedBox(height: 26),
                const _SectionHeader(title: 'ابزارهای مدیریت', subtitle: 'ویژه مدیران بانک سؤال'),
                const SizedBox(height: 12),
                _ModeTile(
                  icon: Icons.quiz_rounded,
                  title: 'مدیریت و انتشار سؤال‌ها',
                  subtitle: 'پیش‌نویس‌ها، بازبینی، انتشار و ویرایش',
                  color: AppTheme.accent,
                  onTap: () => context.push('/admin/questions'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
      ])),
      Container(width: 34, height: 3, decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        gradient: const LinearGradient(colors: [AppTheme.primary, AppTheme.accent]),
      )),
    ],
  );
}

class _ArenaHero extends StatelessWidget {
  const _ArenaHero({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: Ink(
        height: 184,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF5542B8), Color(0xFF28265F), Color(0xFF171D38)],
          ),
          border: Border.all(color: const Color(0xFF8A78FF).withValues(alpha: .42)),
          boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: .18), blurRadius: 28, offset: const Offset(0, 10))],
        ),
        child: Stack(children: [
          Positioned(left: -28, top: -50, child: Container(width: 180, height: 180,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .045)))),
          Positioned(left: 30, bottom: -64, child: Container(width: 145, height: 145,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .08), width: 18)))),
          Positioned(left: 24, top: 24, child: Icon(Icons.bolt_rounded, size: 104, color: AppTheme.accent.withValues(alpha: .19))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 19, 20, 17),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .16), borderRadius: BorderRadius.circular(20)),
                  child: const Text('مسابقه رتبه‌دار', style: TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.bold))),
                const Spacer(),
                const Icon(Icons.bolt_rounded, color: AppTheme.accent, size: 20),
              ]),
              const Spacer(),
              const Text('وقت درخشیدنه!', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 4),
              const Text('با یک دوئل سریع، جایگاهت را در لیگ بالا ببر', style: TextStyle(color: Color(0xFFD8D5F5), fontSize: 11)),
              const SizedBox(height: 13),
              Container(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(13)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('شروع مسابقه', style: TextStyle(color: Color(0xFF29203D), fontWeight: FontWeight.w900, fontSize: 12)),
                  SizedBox(width: 7), Icon(Icons.arrow_back_rounded, color: Color(0xFF29203D), size: 17),
                ])),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class _GameModeCard extends StatelessWidget {
  const _GameModeCard({required this.icon, required this.title, required this.subtitle, required this.color, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 126),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .22)),
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [color.withValues(alpha: .10), AppTheme.surface]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(
            color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 24)),
          const Spacer(),
          const SizedBox(height: 12),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
          const SizedBox(height: 3),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        ]),
      ),
    ),
  );
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({
    required this.displayName, required this.username, required this.avatarUrl,
    required this.level, required this.xp,
  });
  final String displayName, username, level, xp;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xFF39346F), Color(0xFF202744), Color(0xFF171E35)]),
      border: Border.all(color: const Color(0xFF8A78FF).withValues(alpha: .38)),
      boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 8))],
    ),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppTheme.accent, width: 2)),
        child: ClipOval(child: SizedBox(width: 58, height: 58, child: avatarUrl == null
          ? const ColoredBox(color: Color(0xFF35365F), child: Icon(Icons.person_rounded, color: Colors.white, size: 32))
          : Image.network(avatarUrl!, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF35365F), child: Icon(Icons.person_rounded, color: Colors.white, size: 32))))),
      ),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.accent.withValues(alpha: .35))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.military_tech_rounded, color: AppTheme.accent, size: 14),
              const SizedBox(width: 4),
              Text('سطح $level', style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w900)),
            ])),
        ]),
        const SizedBox(height: 3),
        Text('@$username', style: const TextStyle(color: Color(0xFFB5B8D2), fontSize: 11)),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.stars_rounded, color: AppTheme.accent, size: 15),
          const SizedBox(width: 5),
          Text('$xp امتیاز تجربه', style: const TextStyle(color: Color(0xFFE0DDF9), fontSize: 11, fontWeight: FontWeight.w700)),
          const Spacer(),
          const Text('بازیکن فعال', style: TextStyle(color: Color(0xFF9FA9C6), fontSize: 10)),
        ]),
      ])),
    ]),
  );
}

class _PlayerMetric extends StatelessWidget {
  const _PlayerMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}

class _WalletStrip extends StatelessWidget {
  const _WalletStrip({required this.coins, required this.gems});

  final String coins;
  final String gems;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _WalletItem(
            icon: Icons.monetization_on_rounded,
            label: 'سکه',
            value: coins,
            color: AppTheme.accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _WalletItem(
            icon: Icons.diamond_rounded,
            label: 'الماس',
            value: gems,
            color: const Color(0xFF63C9F2),
          ),
        ),
      ],
    );
  }
}

class _WalletItem extends StatelessWidget {
  const _WalletItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: AppTheme.textMuted)),
                Text(value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    )),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountError extends StatelessWidget {
  const _AccountError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _AccountNotice(
      icon: Icons.cloud_off_rounded,
      message: message,
      actionLabel: 'تلاش دوباره',
      onAction: onRetry,
    );
  }
}

class _AccountMissing extends StatelessWidget {
  const _AccountMissing({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _AccountNotice(
      icon: Icons.person_search_rounded,
      message: 'اطلاعات حساب هنوز آماده نیست. یک بار دیگر دریافتش کن.',
      actionLabel: 'بارگذاری مجدد',
      onAction: onRetry,
    );
  }
}

class _AccountNotice extends StatelessWidget {
  const _AccountNotice({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(icon, color: AppTheme.textMuted, size: 30),
            const SizedBox(height: 10),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppTheme.textMuted, height: 1.7)),
            TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        )),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
