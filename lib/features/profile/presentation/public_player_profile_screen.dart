// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class PublicPlayerProfileScreen extends StatefulWidget {
  const PublicPlayerProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  State<PublicPlayerProfileScreen> createState() =>
      _PublicPlayerProfileScreenState();
}

class _PublicPlayerProfileScreenState
    extends State<PublicPlayerProfileScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _digits(Object? value) {
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((char) {
      final index = latin.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _client
          .from('profiles')
          .select('user_id, username, display_name, avatar_path, bio, level, xp, created_at')
          .eq('user_id', widget.userId)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _profile = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت پروفایل بازیکن ممکن نشد.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final path = profile?['avatar_path']?.toString();
    final avatarUrl = path == null || path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : _client.storage.from('avatars').getPublicUrl(path);

    return Scaffold(
      appBar: AppBar(title: const Text('پروفایل بازیکن')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        TextButton(onPressed: _load, child: const Text('تلاش دوباره')),
                      ],
                    ),
                  )
                : profile == null
                    ? const Center(child: Text('این بازیکن پیدا نشد.'))
                    : ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: [Color(0xFF302B68), AppTheme.surface],
                              ),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                color: AppTheme.primary.withValues(alpha: .45),
                              ),
                            ),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 48,
                                  backgroundColor: AppTheme.primary.withValues(alpha: .2),
                                  backgroundImage: avatarUrl == null
                                      ? null
                                      : NetworkImage(avatarUrl),
                                  child: avatarUrl == null
                                      ? const Icon(Icons.person_rounded, size: 48)
                                      : null,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  profile['display_name']?.toString() ?? 'بازیکن',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '@${profile['username'] ?? ''}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(color: AppTheme.textMuted),
                                ),
                                if ((profile['bio']?.toString() ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    profile['bio'].toString(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.textMuted,
                                      height: 1.7,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: _PublicMetric(
                                  label: 'سطح بازیکن',
                                  value: _digits(profile['level'] ?? 1),
                                  icon: Icons.military_tech_rounded,
                                  color: AppTheme.accent,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _PublicMetric(
                                  label: 'امتیاز تجربه',
                                  value: _digits(profile['xp'] ?? 0),
                                  icon: Icons.bolt_rounded,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'اطلاعات عمومی بازیکن',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'نام کاربری',
                                      style: TextStyle(color: AppTheme.textMuted),
                                    ),
                                  ),
                                  Text('@${profile['username'] ?? ''}'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
      ),
    );
  }
}

class _PublicMetric extends StatelessWidget {
  const _PublicMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      );
}
