// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';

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
  List<Map<String, dynamic>> _badges = [];
  String? _profileFrameKey;
  bool _shamsEquipped = false;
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
      var badges = <Map<String, dynamic>>[];
      String? frameKey;
      try {
        final cosmetics = await _client.rpc('get_public_player_cosmetics',
          params: {'p_user_id': widget.userId});
        frameKey = (cosmetics as Map)['profile_frame_key']?.toString();
        _shamsEquipped = (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams';
      } catch (error) {
        debugPrint('Public player cosmetics unavailable: $error');
      }
      try {
        final badgeResult = await _client.rpc(
          'get_public_player_badges',
          params: {'p_user_id': widget.userId},
        );
        final badgeData = Map<String, dynamic>.from(badgeResult as Map);
        badges = (badgeData['badges'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      } catch (error) {
        debugPrint('Public player badges unavailable: $error');
      }
      if (!mounted) return;
      setState(() {
        _profile = data;
        _badges = badges;
        _profileFrameKey = frameKey;
        _shamsEquipped = _shamsEquipped;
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

  Color _badgeColor(String? rarity) {
    switch (rarity) {
      case 'legendary': return const Color(0xFFFFB84D);
      case 'epic': return const Color(0xFFB78CFF);
      case 'rare': return const Color(0xFF62C6F2);
      default: return AppTheme.accent;
    }
  }

  String _rarityLabel(String? rarity) {
    switch (rarity) {
      case 'legendary': return 'افسانه‌ای';
      case 'epic': return 'حماسی';
      case 'rare': return 'کمیاب';
      default: return 'معمولی';
    }
  }

  IconData _badgeIcon(String? key) {
    switch (key) {
      case 'flag': return Icons.flag_rounded;
      case 'fitness': return Icons.fitness_center_rounded;
      case 'workspace_premium': return Icons.workspace_premium_rounded;
      case 'emoji_events': return Icons.emoji_events_rounded;
      case 'school': return Icons.school_rounded;
      case 'psychology': return Icons.psychology_rounded;
      case 'auto_awesome': return Icons.auto_awesome_rounded;
      case 'local_fire_department': return Icons.local_fire_department_rounded;
      case 'category': return Icons.category_rounded;
      default: return Icons.military_tech_rounded;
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
                                PremiumProfileFrame(
                                  frameKey: _profileFrameKey,
                                  size: 96,
                                  child: avatarUrl == null
                                      ? const ColoredBox(
                                          color: Color(0xFF342D5C),
                                          child: Center(child: Icon(Icons.person_rounded, size: 48, color: Colors.white)),
                                        )
                                      : Image.network(avatarUrl, fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => const ColoredBox(
                                            color: Color(0xFF342D5C),
                                            child: Center(child: Icon(Icons.person_rounded, size: 48, color: Colors.white)),
                                          )),
                                ),
                                const SizedBox(height: 14),
                                ShamsName(
                                  name: profile['display_name']?.toString() ?? 'بازیکن',
                                  equipped: _shamsEquipped,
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
                          const SizedBox(height: 22),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'نشان‌های افتخار',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppTheme.accent.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _digits(_badges.length),
                                  style: const TextStyle(
                                    color: AppTheme.accent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 11),
                          if (_badges.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppTheme.primary.withValues(alpha: .16)),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.workspace_premium_outlined, color: AppTheme.textMuted, size: 28),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'این بازیکن هنوز نشانی آزاد نکرده است.',
                                      style: TextStyle(color: AppTheme.textMuted, height: 1.5),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            GridView.builder(
                              itemCount: _badges.length,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: .9,
                              ),
                              itemBuilder: (context, index) {
                                final badge = _badges[index];
                                return _PublicBadgeTile(
                                  title: badge['title']?.toString() ?? 'نشان',
                                  description: badge['description']?.toString() ?? '',
                                  icon: _badgeIcon(badge['icon_key']?.toString()),
                                  color: _badgeColor(badge['rarity']?.toString()),
                                  rarity: _rarityLabel(badge['rarity']?.toString()),
                                );
                              },
                            ),
                          const SizedBox(height: 22),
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

class _PublicBadgeTile extends StatelessWidget {
  const _PublicBadgeTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.rarity,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final String rarity;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: description,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: color.withValues(alpha: .42)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: .18),
                ),
                child: Icon(icon, color: color, size: 25),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                rarity,
                style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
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
