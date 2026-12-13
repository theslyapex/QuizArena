import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  bool _saving = false;
  final Map<String, bool> _settings = {
    'direct_messages': true, 'clan_messages': true, 'friend_requests': true,
    'game_requests': true, 'clan_events': true, 'rewards': true, 'system': true,
  };
  final _items = const [
    ('direct_messages', 'پیام‌های خصوصی', 'پیام‌های دوستان و گفتگوهای مستقیم', Icons.chat_rounded, Color(0xFF8B78FF)),
    ('clan_messages', 'پیام‌های کلن', 'پیام اعضا در گفت‌وگوی کلن', Icons.groups_rounded, Color(0xFF55C9A5)),
    ('friend_requests', 'درخواست‌های دوستی', 'درخواست دوستی و تغییر وضعیت ارتباط', Icons.person_add_alt_1_rounded, Color(0xFF65B7F5)),
    ('game_requests', 'درخواست‌ها و دعوت‌های بازی', 'دعوت دوئل، اتاق نبرد و چالش‌ها', Icons.sports_esports_rounded, Color(0xFFFFC45B)),
    ('clan_events', 'رویدادهای کلن', 'دعوت کلن، رقابت‌ها و رویدادهای گروهی', Icons.shield_rounded, Color(0xFFB88CFF)),
    ('rewards', 'جوایز و پیشرفت', 'ارتقای سطح، مأموریت و پاداش‌ها', Icons.emoji_events_rounded, Color(0xFFFFD166)),
    ('system', 'اعلان‌های سیستمی', 'اطلاعیه‌ها و پیام‌های مهم برنامه', Icons.notifications_active_rounded, Color(0xFF9CA9C7)),
  ];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final uid = _db.auth.currentUser!.id;
      final row = await _db.from('user_notification_preferences').select('settings').eq('user_id', uid).maybeSingle();
      if (row?['settings'] is Map) {
        final values = Map<String, dynamic>.from(row!['settings']);
        for (final key in _settings.keys) { _settings[key] = values[key] != false; }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(String key, bool value) async {
    final previous = _settings[key] ?? true;
    setState(() { _settings[key] = value; _saving = true; });
    try {
      await _db.from('user_notification_preferences').upsert({
        'user_id': _db.auth.currentUser!.id, 'settings': _settings,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      if (mounted) {
        setState(() => _settings[key] = previous);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ذخیره تنظیمات اعلان انجام نشد.')));
      }
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات اعلان‌ها'), actions: [
        if (_saving) const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      ]),
      body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(colors: [Color(0xFF30265A), Color(0xFF1B2338)]),
            border: Border.all(color: AppTheme.primary.withValues(alpha: .35))),
            child: const Row(children: [
              Icon(Icons.tune_rounded, color: Color(0xFFFFD166), size: 28),
              SizedBox(width: 12),
              Expanded(child: Text('اعلان‌هایی را که می‌خواهی دریافت کنی انتخاب کن. تغییرات بلافاصله برای حساب تو ذخیره می‌شوند.',
                style: TextStyle(fontSize: 12, height: 1.7, color: Colors.white))),
            ])),
          const SizedBox(height: 14),
          ..._items.map((item) => Card(
            color: AppTheme.surface,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: SwitchListTile.adaptive(
              value: _settings[item.$1] ?? true,
              onChanged: _saving ? null : (value) => _set(item.$1, value),
              secondary: Container(width: 42, height: 42, decoration: BoxDecoration(
                color: item.$5.withValues(alpha: .14), borderRadius: BorderRadius.circular(13)),
                child: Icon(item.$4, color: item.$5)),
              title: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              subtitle: Text(item.$3, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
              activeColor: item.$5,
            ),
          )),
        ],
      ),
    );
  }
}
