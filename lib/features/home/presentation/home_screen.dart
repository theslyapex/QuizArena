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
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('میدان رقابت'),
            SizedBox(height: 2),
            Text(
              'آماده‌ای دانشت رو محک بزنی؟',
              style: TextStyle(
                color: AppTheme.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'منوی اصلی',
            onPressed: () async {
              await context.push('/menu');
              if (mounted) await _loadAccount();
            },
            icon: const Icon(Icons.menu_rounded, size: 28),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadAccount,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: CircularProgressIndicator()),
                )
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
                          : _client.storage
                              .from('avatars')
                              .getPublicUrl(profile['avatar_path'].toString()))
                      : null,
                  level: _digits(profile['level'] ?? 1),
                  xp: _digits(profile['xp'] ?? 0),
                ),
                const SizedBox(height: 14),
                _WalletStrip(
                  coins: _digits(wallet['coins'] ?? 0),
                  gems: _digits(wallet['gems'] ?? 0),
                ),
              ],
              const SizedBox(height: 28),
              Text(
                'یک مسابقه شروع کن',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 14),
              _ModeTile(
                icon: Icons.sports_esports_rounded,
                title: 'دعوت از دوستان',
                subtitle: 'یک دوست را به دوئل اختصاصی دعوت کن',
                color: AppTheme.accent,
                onTap: () => context.push('/social'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.bolt_rounded,
                title: 'دوئل سریع رتبه‌دار',
                subtitle: 'رقابت یک‌به‌یک برای امتیاز لیگ و صعود فصلی',
                color: AppTheme.primary,
                onTap: () => context.push('/quick-matchmaking'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.groups_rounded,
                title: 'نبرد گروهی',
                subtitle: 'اتاق بساز، کد بده و با ۳ تا ۸ نفر رقابت کن',
                color: const Color(0xFF16A78A),
                onTap: () => context.push('/battle'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.hourglass_bottom_rounded,
                title: 'چالش غیرهم‌زمان',
                subtitle: 'با دوستانت رقابت کن، حتی بدون حضور هم‌زمان',
                color: const Color(0xFFE59B3D),
                onTap: () => context.push('/async-challenges'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.auto_awesome_rounded,
                title: 'تمرین آزاد',
                subtitle: 'تمرین با بانک سؤال و دریافت سکه بدون تأثیر بر رتبه لیگ',
                color: const Color(0xFFFFC96B),
                onTap: () => context.push('/free-practice'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.emoji_events_rounded,
                title: 'فصل و لیگ',
                subtitle: 'جدول رتبه‌بندی، صعود و جوایز فصلی',
                color: AppTheme.accent,
                onTap: () => context.push('/season-league'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.storefront_rounded,
                title: 'فروشگاه بازی',
                subtitle: 'بسته‌های سکه، الماس و آیتم‌های ویژه',
                color: AppTheme.accent,
                onTap: () => context.push('/store'),
              ),
              const SizedBox(height: 28),
              Text(
                'پیشرفت و پاداش',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.task_alt_rounded,
                title: 'مأموریت‌ها و دستاوردها',
                subtitle: 'پاداش روزانه، چالش‌های هفتگی و افتخارات دائمی',
                color: const Color(0xFFB69CFF),
                onTap: () => context.push('/missions'),
              ),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.military_tech_rounded,
                title: 'سطح و پیشرفت بازیکن',
                subtitle: 'XP، ارتقای سطح، جوایز و تاریخچه پیشرفت',
                color: const Color(0xFFFFC96B),
                onTap: () => context.push('/progression'),
              ),
              if (_isQuestionAdmin) ...[
                const SizedBox(height: 28),
                Text(
                  'ابزارهای مدیریت',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                _ModeTile(
                  icon: Icons.quiz_rounded,
                  title: 'مدیریت و انتشار سؤال‌ها',
                  subtitle: 'مشاهده سؤال‌های منتشرشده، پیش‌نویس‌ها و بازبینی، ساخت و ویرایش سؤال',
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

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({
    required this.displayName,
    required this.username,
    required this.avatarUrl,
    required this.level,
    required this.xp,
  });

  final String displayName;
  final String username;
  final String? avatarUrl;
  final String level;
  final String xp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppTheme.primary.withValues(alpha: 0.28),
            AppTheme.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(18),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: avatarUrl == null
                  ? const Icon(Icons.person_rounded,
                      color: AppTheme.textPrimary, size: 32)
                  : Image.network(
                      avatarUrl!,
                      fit: BoxFit.cover,
                      width: 54,
                      height: 54,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.person_rounded,
                        color: AppTheme.textPrimary,
                        size: 32,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text('@$username',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _PlayerMetric(label: 'سطح', value: level),
                    const SizedBox(width: 18),
                    _PlayerMetric(label: 'امتیاز تجربه', value: xp),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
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
