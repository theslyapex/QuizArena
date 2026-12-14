// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  bool _isQuestionAdmin = false;
  bool _isMatchModerator = false;
  bool _isClanModerator = false;
  bool _checkingAccess = true;
  int _unreadMessages = 0;
  int _unreadNotifications = 0;
  bool _loadingCounts = true;
  String _searchQuery = '';
  bool _alphabetical = false;
  RealtimeChannel? _countsChannel;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _checkAccess();
    _loadUnreadCounts();
    _countsChannel = _client
        .channel('menu-unread-counts')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          callback: (_) => _loadUnreadCounts(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _loadUnreadCounts(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_members',
          callback: (_) => _loadUnreadCounts(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _countsChannel;
    if (channel != null) _client.removeChannel(channel);
    super.dispose();
  }

  Future<void> _loadUnreadCounts() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      final notificationRows = await _client
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .eq('is_read', false)
          .limit(1000);
      final conversations = await _client
          .from('conversations')
          .select('id')
          .eq('kind', 'direct')
          .order('created_at', ascending: false)
          .limit(100);
      final ids = List<Map<String, dynamic>>.from(conversations)
          .map((row) => row['id'] as String)
          .toList();
      var unreadMessages = 0;
      if (ids.isNotEmpty) {
        final members = await _client
            .from('conversation_members')
            .select('conversation_id, last_read_at')
            .eq('user_id', user.id)
            .inFilter('conversation_id', ids);
        final readAtByConversation = <String, DateTime>{};
        for (final row in List<Map<String, dynamic>>.from(members)) {
          final raw = row['last_read_at'];
          readAtByConversation[row['conversation_id'] as String] = raw == null
              ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
              : DateTime.parse(raw.toString()).toUtc();
        }
        final messageRows = await _client
            .from('messages')
            .select('conversation_id, sender_id, created_at')
            .inFilter('conversation_id', ids)
            .order('created_at', ascending: false)
            .limit(1000);
        for (final row in List<Map<String, dynamic>>.from(messageRows)) {
          if (row['sender_id'] == user.id) continue;
          final readAt = readAtByConversation[row['conversation_id'] as String];
          final createdAt = DateTime.parse(row['created_at'].toString()).toUtc();
          if (readAt == null || createdAt.isAfter(readAt)) unreadMessages++;
        }
      }
      if (!mounted) return;
      setState(() {
        _unreadNotifications = List<Map<String, dynamic>>.from(notificationRows).length;
        _unreadMessages = unreadMessages;
        _loadingCounts = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingCounts = false);
    }
  }

  Future<void> _openSupportCenter() async {
    final uri = Uri.parse('https://alishams.ir/contact-center.html');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('باز کردن مرکز پشتیبانی ممکن نشد. دوباره تلاش کن.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('در حال حاضر امکان باز کردن مرکز پشتیبانی وجود ندارد.')),
      );
    }
  }

  Future<void> _checkAccess() async {
    final results = await Future.wait([
      _client.rpc('get_question_admin_data').then((_) => true).catchError((_) => false),
      _client.rpc('get_match_integrity_overview').then((_) => true).catchError((_) => false),
      _client.rpc('get_clan_moderation_overview').then((_) => true).catchError((_) => false),
    ]);
    if (!mounted) return;
    setState(() {
      _isQuestionAdmin = results[0];
      _isMatchModerator = results[1];
      _isClanModerator = results[2];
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
          const SizedBox(height: 20),
          TextField(
            textDirection: TextDirection.rtl,
            onChanged: (value) => setState(() => _searchQuery = value.trim()),
            decoration: InputDecoration(
              hintText: 'جست‌وجو در منو...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isEmpty ? null : IconButton(
                tooltip: 'پاک کردن جست‌وجو',
                onPressed: () => setState(() => _searchQuery = ''),
                icon: const Icon(Icons.close_rounded),
              ),
              filled: true,
              fillColor: AppTheme.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              selected: _alphabetical,
              avatar: Icon(_alphabetical ? Icons.sort_by_alpha_rounded : Icons.view_agenda_rounded, size: 18),
              label: Text(_alphabetical ? 'مرتب‌سازی الفبایی فعال' : 'مرتب‌سازی الفبایی'),
              onSelected: (value) => setState(() => _alphabetical = value),
            ),
          ),
          const SizedBox(height: 12),
          _MenuSection(
            title: 'ارتباطات و حساب',
            query: _searchQuery,
            alphabetical: _alphabetical,
            items: [
              _MenuItem(Icons.account_circle_outlined, 'پروفایل بازیکن', 'اطلاعات و آمار حساب', () => context.push('/profile')),
              _MenuItem(Icons.people_alt_outlined, 'جامعه بازیکنان', 'جست‌وجو و مدیریت دوستان', () => context.push('/social')),
              _MenuItem(Icons.groups_rounded, 'کلن‌ها و رقابت تیمی', 'ساخت کلن، عضوگیری و لیگ بین تیم‌ها', () => context.push('/clans')),
              _MenuItem(Icons.chat_bubble_outline_rounded, 'گفتگوها', 'پیام‌های خصوصی و گفتگوها', () => context.push('/chats'), badge: _loadingCounts ? null : _unreadMessages),
              _MenuItem(Icons.history_rounded, 'تاریخچه بازی', 'آرشیو کامل مسابقه‌ها و نتیجه رقابت‌ها', () => context.push('/game-history')),
              _MenuItem(Icons.quiz_rounded, 'سوالات متداول', 'راهنمای امکانات و پاسخ پرسش‌های رایج بازی', () => context.push('/faq')),
              _MenuItem(Icons.info_outline_rounded, 'درباره ما', 'آشنایی با Quiz Arena و استودیو دیجیتال علی شمس', () => context.push('/about')),
              _MenuItem(Icons.support_agent_rounded, 'پشتیبانی', 'ارتباط با پشتیبانی و ثبت درخواست', _openSupportCenter),
              _MenuItem(Icons.sports_esports_rounded, 'دعوت‌های مسابقه', 'درخواست‌های دوئل دوستان', () => context.push('/match-invitations')),
              _MenuItem(Icons.notifications_none_rounded, 'اعلان‌ها', 'رویدادها و پیام‌های جدید', () => context.push('/notifications'), badge: _loadingCounts ? null : _unreadNotifications),
              _MenuItem(Icons.tune_rounded, 'تنظیمات اعلان‌ها', 'مدیریت جداگانه انواع اعلان‌ها', () => context.push('/notification-settings')),
            ],
          ),
          const SizedBox(height: 18),
          _MenuSection(
            title: 'اقتصاد و فروشگاه',
            query: _searchQuery,
            alphabetical: _alphabetical,
            items: [
              _MenuItem(Icons.storefront_rounded, 'فروشگاه بازی', 'بسته‌های سکه، الماس و آیتم‌های ویژه', () => context.push('/store')),
            ],
          ),
          const SizedBox(height: 18),
          _MenuSection(
            title: 'رقابت و پیشرفت',
            query: _searchQuery,
            alphabetical: _alphabetical,
            items: [
              _MenuItem(Icons.auto_awesome_rounded, 'تمرین آزاد', 'تمرین با بانک سؤال و دریافت سکه', () => context.push('/free-practice')),
              _MenuItem(Icons.emoji_events_rounded, 'فصل و لیگ', 'جدول رتبه‌بندی و جوایز فصلی', () => context.push('/season-league')),
              _MenuItem(Icons.task_alt_rounded, 'مأموریت‌ها و دستاوردها', 'پاداش‌های روزانه و هفتگی', () => context.push('/missions')),
              _MenuItem(Icons.military_tech_rounded, 'سطح و پیشرفت', 'تجربه، ارتقای سطح و جوایز', () => context.push('/progression')),
              _MenuItem(Icons.gavel_rounded, 'سوابق انضباطی', 'محدودیت‌ها و درخواست‌های اعتراض', () => context.push('/discipline')),
            ],
          ),
          if (_checkingAccess || _isQuestionAdmin || _isMatchModerator || _isClanModerator) ...[
            const SizedBox(height: 18),
            _MenuSection(
              title: 'مدیریت',
              query: _searchQuery,
              alphabetical: _alphabetical,
              items: [
                if (_isQuestionAdmin)
                  _MenuItem(Icons.quiz_outlined, 'مدیریت بانک سؤال', 'بازبینی و انتشار پرسش‌ها', () => context.push('/admin/questions')),
                if (_isMatchModerator)
                  _MenuItem(Icons.shield_outlined, 'سلامت رقابت', 'گزارش‌ها و بررسی تخلفات', () => context.push('/admin/match-integrity')),
                if (_isClanModerator)
                  _MenuItem(Icons.gavel_rounded, 'نظارت بر گفت‌وگوی کلن', 'بررسی گزارش پیام‌ها و محدودسازی حساب‌ها', () => context.push('/admin/clan-moderation')),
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
  const _MenuSection({
    required this.title,
    required this.items,
    required this.query,
    required this.alphabetical,
  });
  final String title;
  final List<_MenuItem> items;
  final String query;
  final bool alphabetical;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.toLowerCase();
    final visibleItems = items.where((item) =>
      normalizedQuery.isEmpty ||
      item.title.toLowerCase().contains(normalizedQuery) ||
      item.subtitle.toLowerCase().contains(normalizedQuery)
    ).toList();
    if (alphabetical) visibleItems.sort((a, b) => a.title.compareTo(b.title));
    if (visibleItems.isEmpty) return const SizedBox.shrink();
    return Column(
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
            for (var i = 0; i < visibleItems.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 58),
              visibleItems[i],
            ],
          ],
        ),
      ),
    ],
  );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem(this.icon, this.title, this.subtitle, this.onTap, {this.badge});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final int? badge;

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
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (badge != null && badge! > 0) ...[
          Container(
            constraints: const BoxConstraints(minWidth: 22),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(20)),
            child: Text(
              badge! > 99 ? '۹۹+' : _persianDigits(badge!),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
        ],
        const Icon(Icons.chevron_left_rounded, size: 20, color: AppTheme.textMuted),
      ],
    ),
  );
}

String _persianDigits(int value) {
  const latin = '0123456789';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  return value.toString().split('').map((char) {
    final index = latin.indexOf(char);
    return index < 0 ? char : persian[index];
  }).join();
}
