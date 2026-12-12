// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  bool _isQuestionAdmin = false;
  bool _isMatchModerator = false;
  bool _checkingAccess = true;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final results = await Future.wait([
      _client.rpc('get_question_admin_data').then((_) => true).catchError((_) => false),
      _client.rpc('get_match_integrity_overview').then((_) => true).catchError((_) => false),
    ]);
    if (!mounted) return;
    setState(() {
      _isQuestionAdmin = results[0];
      _isMatchModerator = results[1];
      _checkingAccess = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = _client.auth.currentUser;
    final email = user?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('منوی برنامه'),
        leading: IconButton(
          tooltip: 'بازگشت',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF302B68), AppTheme.surface],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.primary.withValues(alpha: .35)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 25,
                  backgroundColor: Color(0x443F36A8),
                  child: Icon(Icons.person_rounded, size: 29),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('حساب کاربری', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                      const SizedBox(height: 3),
                      Text(email, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'مشاهده پروفایل',
                  onPressed: () => context.push('/profile'),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _MenuSection(
            title: 'ارتباطات و حساب',
            items: [
              _MenuItem(Icons.account_circle_outlined, 'پروفایل بازیکن', 'اطلاعات و آمار حساب', () => context.push('/profile')),
              _MenuItem(Icons.people_alt_outlined, 'جامعه بازیکنان', 'جست‌وجو و مدیریت دوستان', () => context.push('/social')),
              _MenuItem(Icons.chat_bubble_outline_rounded, 'گفتگوها', 'پیام‌های خصوصی و گفتگوها', () => context.push('/chats')),
              _MenuItem(Icons.sports_esports_rounded, 'دعوت‌های مسابقه', 'درخواست‌های دوئل دوستان', () => context.push('/match-invitations')),
              _MenuItem(Icons.notifications_none_rounded, 'اعلان‌ها', 'رویدادها و پیام‌های جدید', () => context.push('/notifications')),
            ],
          ),
          const SizedBox(height: 18),
          _MenuSection(
            title: 'رقابت و پیشرفت',
            items: [
              _MenuItem(Icons.emoji_events_rounded, 'فصل و لیگ', 'جدول رتبه‌بندی و جوایز فصلی', () => context.push('/season-league')),
              _MenuItem(Icons.task_alt_rounded, 'مأموریت‌ها و دستاوردها', 'پاداش‌های روزانه و هفتگی', () => context.push('/missions')),
              _MenuItem(Icons.military_tech_rounded, 'سطح و پیشرفت', 'تجربه، ارتقای سطح و جوایز', () => context.push('/progression')),
              _MenuItem(Icons.gavel_rounded, 'سوابق انضباطی', 'محدودیت‌ها و درخواست‌های اعتراض', () => context.push('/discipline')),
            ],
          ),
          if (_checkingAccess || _isQuestionAdmin || _isMatchModerator) ...[
            const SizedBox(height: 18),
            _MenuSection(
              title: 'مدیریت',
              items: [
                if (_isQuestionAdmin)
                  _MenuItem(Icons.quiz_outlined, 'مدیریت بانک سؤال', 'بازبینی و انتشار پرسش‌ها', () => context.push('/admin/questions')),
                if (_isMatchModerator)
                  _MenuItem(Icons.shield_outlined, 'سلامت رقابت', 'گزارش‌ها و بررسی تخلفات', () => context.push('/admin/match-integrity')),
                if (_checkingAccess)
                  const _MenuItem(Icons.lock_outline_rounded, 'در حال بررسی دسترسی‌ها', 'بخش‌های مدیریتی در حال بارگذاری', null),
              ],
            ),
          ],
          const SizedBox(height: 22),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              leading: const Icon(Icons.logout_rounded, color: Color(0xFFE78383)),
              title: const Text('خروج از حساب'),
              subtitle: const Text('خروج امن از حساب کاربری فعلی'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () async {
                await _client.auth.signOut();
              },
            ),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text('Quiz Arena', style: TextStyle(color: AppTheme.textMuted, letterSpacing: 1.2)),
          ),
        ],
      ),
    );
  }
}

class _MenuSection extends StatelessWidget {
  const _MenuSection({required this.title, required this.items});
  final String title;
  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(right: 4, bottom: 9),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      ),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 58),
              items[i],
            ],
          ],
        ),
      ),
    ],
  );
}

class _MenuItem extends StatelessWidget {
  const _MenuItem(this.icon, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: AppTheme.accent, size: 22),
    ),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
    subtitle: Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
    trailing: const Icon(Icons.chevron_left_rounded, size: 20, color: AppTheme.textMuted),
  );
}
