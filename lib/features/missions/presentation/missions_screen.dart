import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});

  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  final _client = Supabase.instance.client;
  Map<String, dynamic>? _overview;
  bool _loading = true;
  bool _claimingLogin = false;
  final Set<String> _claimingMissions = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _client.rpc('get_missions_overview');
      if (!mounted) return;
      setState(() {
        _overview = Map<String, dynamic>.from(result as Map);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('دریافت مأموریت‌ها انجام نشد. دوباره تلاش کن.')),
      );
    }
  }

  Future<void> _claimLogin() async {
    setState(() => _claimingLogin = true);
    try {
      final result = await _client.rpc('claim_daily_login_reward');
      final data = Map<String, dynamic>.from(result as Map);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('پاداش ورود دریافت شد: ' + _digits(data['coins']) + ' سکه و ' + _digits(data['gems']) + ' الماس')),
      );
      await _load();
    } on PostgrestException catch (error) {
      debugPrint('Daily login reward RPC failed: ${error.code} ${error.message}');
      if (!mounted) return;
      final message = error.code == '23505'
          ? 'پاداش امروز قبلاً دریافت شده است.'
          : 'دریافت پاداش با خطای سرور روبه‌رو شد. صفحه را تازه کن و دوباره تلاش کن.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      debugPrint('Daily login reward failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرویس پاداش برقرار نشد. دوباره تلاش کن.')),
      );
    } finally {
      if (mounted) setState(() => _claimingLogin = false);
    }
  }

  Future<void> _claimMission(Map<String, dynamic> mission) async {
    final id = mission['mission_id'].toString();
    setState(() => _claimingMissions.add(id));
    try {
      final result = await _client.rpc('claim_mission_reward', params: {
        'p_mission_id': id,
        'p_period_start': mission['period_start'].toString(),
      });
      final data = Map<String, dynamic>.from(result as Map);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('پاداش دریافت شد: ' + _digits(data['coins']) + ' سکه، ' +
              _digits(data['gems']) + ' الماس و ' + _digits(data['xp']) + ' XP'),
        ),
      );
      await _load();
    } on PostgrestException catch (error) {
      debugPrint('Mission reward RPC failed: ${error.code} ${error.message} ${error.details}');
      if (!mounted) return;
      final message = error.code == '23505'
          ? 'این پاداش قبلاً دریافت شده است.'
          : error.code == '55000'
              ? 'هنوز شرایط تکمیل مأموریت برقرار نیست. صفحه را تازه کن.'
              : 'دریافت پاداش با خطای سرور روبه‌رو شد. دوباره تلاش کن.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      debugPrint('Mission reward failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرویس پاداش برقرار نشد. دوباره تلاش کن.')),
      );
    } finally {
      if (mounted) setState(() => _claimingMissions.remove(id));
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

  List<Map<String, dynamic>> _missions(String type) {
    final raw = _overview?['missions'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => item['type'] == type)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final login = Map<String, dynamic>.from(
      (_overview?['daily_login'] as Map?) ?? const {},
    );
    final streak = (login['current_streak'] as num?)?.toInt() ?? 0;
    final claimedToday = login['claimed_today'] == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('مأموریت‌ها و دستاوردها'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && _overview == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                  children: [
                    _DailyLoginCard(
                      streak: _digits(streak),
                      streakValue: streak,
                      bestStreak: _digits(login['best_streak'] ?? 0),
                      claimed: claimedToday,
                      loading: _claimingLogin,
                      onClaim: _claimLogin,
                    ),
                    const SizedBox(height: 24),
                    _sectionTitle(context, 'مأموریت‌های روزانه', 'هر روز تازه می‌شوند'),
                    const SizedBox(height: 10),
                    ..._missionCards(_missions('daily')),
                    const SizedBox(height: 22),
                    _sectionTitle(context, 'چالش‌های هفتگی', 'برای پاداش‌های بزرگ‌تر'),
                    const SizedBox(height: 10),
                    ..._missionCards(_missions('weekly')),
                    const SizedBox(height: 22),
                    _sectionTitle(context, 'دستاوردهای دائمی', 'پیشرفت‌هایی که همیشه باقی می‌مانند'),
                    const SizedBox(height: 10),
                    ..._missionCards(_missions('achievement')),
                    if (_overview == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 30),
                        child: Center(child: Text('برای نمایش مأموریت‌ها، صفحه را تازه کن.')),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
      ],
    );
  }

  List<Widget> _missionCards(List<Map<String, dynamic>> missions) {
    if (missions.isEmpty) {
      return [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('فعلاً مأموریتی در این بخش وجود ندارد.', style: TextStyle(color: AppTheme.textMuted)),
          ),
        ),
      ];
    }
    return missions.map((mission) {
      final progress = (mission['progress'] as num?)?.toInt() ?? 0;
      final target = (mission['target'] as num?)?.toInt() ?? 1;
      final ratio = (progress / target).clamp(0.0, 1.0);
      final completed = mission['completed_at'] != null;
      final claimed = mission['claimed_at'] != null;
      final id = mission['mission_id'].toString();
      final busy = _claimingMissions.contains(id);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          color: const Color(0xFF1B223A),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: completed ? AppTheme.accent.withValues(alpha: .38) : const Color(0xFF35415F))),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        mission['type'] == 'achievement' ? Icons.workspace_premium_rounded : Icons.flag_rounded,
                        color: AppTheme.accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(mission['title']?.toString() ?? 'مأموریت', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(mission['description']?.toString() ?? '', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.5)),
                        ],
                      ),
                    ),
                    if (claimed)
                      const Icon(Icons.check_circle_rounded, color: Color(0xFF49C68A))
                    else if (completed)
                      const Icon(Icons.card_giftcard_rounded, color: AppTheme.accent),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 9,
                          backgroundColor: const Color(0xFF10182B),
                          valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(_digits(progress) + ' / ' + _digits(target), style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _reward(Icons.monetization_on_rounded, _digits(mission['reward_coins'] ?? 0), AppTheme.accent),
                    const SizedBox(width: 12),
                    _reward(Icons.diamond_rounded, _digits(mission['reward_gems'] ?? 0), const Color(0xFF63C9F2)),
                    const SizedBox(width: 12),
                    _reward(Icons.bolt_rounded, _digits(mission['reward_xp'] ?? 0), const Color(0xFFB69CFF)),
                    const Spacer(),
                    if (completed && !claimed)
                      FilledButton.tonal(
                        onPressed: busy ? null : () => _claimMission(mission),
                        child: busy
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('دریافت پاداش'),
                      )
                    else if (claimed)
                      const Text('دریافت شد', style: TextStyle(color: Color(0xFF49C68A), fontSize: 12, fontWeight: FontWeight.bold))
                    else
                      const Text('در حال پیشرفت', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _reward(IconData icon, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _DailyLoginCard extends StatelessWidget {
  const _DailyLoginCard({
    required this.streak,
    required this.streakValue,
    required this.bestStreak,
    required this.claimed,
    required this.loading,
    required this.onClaim,
  });

  final String streak;
  final int streakValue;
  final String bestStreak;
  final bool claimed;
  final bool loading;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF3B2A72), Color(0xFF191B35)],
        ),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department_rounded, color: Color(0xFFFFB45E), size: 30),
              const SizedBox(width: 9),
              const Expanded(child: Text('پاداش ورود روزانه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
              Text(streak + ' روز متوالی', style: const TextStyle(color: Color(0xFFFFC77A), fontSize: 12, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 9),
          Text('بهترین زنجیره ورود: ' + bestStreak + ' روز', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 16),
          Row(
            children: List.generate(7, (index) {
              final day = index + 1;
              final reached = streakValue % 7 >= day || claimed && streakValue % 7 == 0;
              return Expanded(
                child: Container(
                  margin: EdgeInsetsDirectional.only(end: index == 6 ? 0 : 6),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: reached ? const Color(0xFF6E55B5) : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Icon(day == 7 ? Icons.diamond_rounded : Icons.monetization_on_rounded, size: 15, color: day == 7 ? const Color(0xFF75D9FF) : const Color(0xFFFFC56E)),
                      const SizedBox(height: 4),
                      Text(_persian(day), style: const TextStyle(fontSize: 10, color: Colors.white)),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: claimed || loading ? null : onClaim,
              child: loading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(claimed ? 'پاداش امروز دریافت شده' : 'دریافت پاداش امروز'),
            ),
          ),
          const SizedBox(height: 7),
          const Text('پاداش سکه هر روز افزایش می‌یابد و روز هفتم یک الماس اضافه می‌گیری.', style: TextStyle(color: Colors.white60, fontSize: 11, height: 1.5)),
        ],
      ),
    );
  }

  String _persian(int value) {
    const digits = '۰۱۲۳۴۵۶۷۸۹';
    return digits[value];
  }
}
