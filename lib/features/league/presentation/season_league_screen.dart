// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';

class SeasonLeagueScreen extends StatefulWidget {
  const SeasonLeagueScreen({super.key});
  @override
  State<SeasonLeagueScreen> createState() => _SeasonLeagueScreenState();
}

class _SeasonLeagueScreenState extends State<SeasonLeagueScreen> {
  final _db = Supabase.instance.client;
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _rewardTrack;
  final Set<int> _claimingMilestones = {};
  bool _loading = true;
  String? _error;
  String? _selectedSeasonId;
  final Map<String, String?> _profileFrames = {};
  final Map<String, bool> _profileShams = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? seasonId}) async {
    setState(() { _loading = true; _error = null; _selectedSeasonId = seasonId; });
    try {
      final result = await _db.rpc('get_season_overview', params: {'p_season_id': seasonId});
      final data = Map<String, dynamic>.from(result as Map);
      Map<String, dynamic>? rewardTrack;
      try {
        final track = await _db.rpc('get_season_reward_track', params: {'p_season_id': (data['season'] as Map?)?['id']});
        rewardTrack = Map<String, dynamic>.from(track as Map);
      } catch (_) {}
      final rows = data['leaderboard'] is List ? List<dynamic>.from(data['leaderboard']) : <dynamic>[];
      final ids = rows.whereType<Map>().map((p) => p['user_id']?.toString() ?? '').where((id) => id.isNotEmpty).toSet();
      final frames = await Future.wait(ids.map((id) async {
        try {
          final cosmetics = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['profile_frame_key']?.toString());
        } catch (_) {
          return MapEntry<String, String?>(id, null);
        }
      }));

      final shams = await Future.wait(ids.map((id) async {
        try { final cosmetics = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id}); return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams'); }
        catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      if (!mounted) return;
      setState(() {
        _profileFrames
          ..clear()
          ..addEntries(frames);
        _profileShams..clear()..addEntries(shams);
        _data = data;
        _rewardTrack = rewardTrack;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'دریافت اطلاعات فصل و لیگ انجام نشد.'; _loading = false; });
    }
  }

  String _digits(Object? value) {
    const latin = '0123456789', persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i = latin.indexOf(c);
      return i < 0 ? c : persian[i];
    }).join();
  }

  String _tierName(String? tier) => switch (tier) {
    'silver' => 'نقره‌ای', 'gold' => 'طلایی', 'platinum' => 'پلاتین',
    'diamond' => 'الماس', _ => 'برنز',
  };

  IconData _tierIcon(String? tier) => switch (tier) {
    'silver' => Icons.military_tech_rounded, 'gold' => Icons.workspace_premium_rounded,
    'platinum' => Icons.shield_rounded, 'diamond' => Icons.diamond_rounded,
    _ => Icons.shield_outlined,
  };

  Color _tierColor(String? tier) => switch (tier) {
    'silver' => const Color(0xFFB8C5D6), 'gold' => const Color(0xFFFFC857),
    'platinum' => const Color(0xFF71D2D1), 'diamond' => const Color(0xFF8C9EFF),
    _ => const Color(0xFFCD8A58),
  };

  String _date(Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (date == null) return 'نامشخص';
    return '${_digits(date.year)}/${_digits(date.month.toString().padLeft(2, '0'))}/${_digits(date.day.toString().padLeft(2, '0'))}';
  }

  Widget _avatar(Map<String, dynamic> player) {
    final path = player['avatar_path']?.toString();
    final url = path == null || path.isEmpty ? null : _db.storage.from('avatars').getPublicUrl(path);
    return PremiumProfileFrame(
      frameKey: _profileFrames[player['user_id']?.toString()],
      size: 42,
      child: CircleAvatar(
      radius: 21,
      backgroundColor: AppTheme.primary.withValues(alpha: .2),
      backgroundImage: url == null ? null : NetworkImage(url),
      child: url == null ? const Icon(Icons.person_rounded) : null,
      ),
    );
  }

  Widget _metric(String label, String value, IconData icon) => Expanded(
    child: Column(children: [
      Icon(icon, size: 19, color: AppTheme.accent),
      const SizedBox(height: 5),
      Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
    ]),
  );

  Widget _seasonCard(Map<String, dynamic> season, Map<String, dynamic> league) {
    final tier = league['current_tier']?.toString() ?? 'bronze';
    final end = DateTime.tryParse(season['ends_at']?.toString() ?? '')?.toLocal();
    final days = end == null ? 0 : end.difference(DateTime.now()).inDays.clamp(0, 9999);
    final finished = season['status'] == 'finished';
    final color = _tierColor(tier);
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF5543A7), Color(0xFF29264F), Color(0xFF171E35)]),
        border: Border.all(color: color.withValues(alpha: .48)),
        boxShadow: [BoxShadow(color: color.withValues(alpha: .13), blurRadius: 26, offset: const Offset(0, 9))],
      ),
      child: Stack(children: [
        Positioned(left: -12, top: 8, child: Icon(_tierIcon(tier), size: 130, color: color.withValues(alpha: .09))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(
              color: color.withValues(alpha: .17), borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: .45))),
              child: Icon(_tierIcon(tier), color: color, size: 29)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(season['title_fa']?.toString() ?? 'فصل رقابتی',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              const Text('فصل رقابت‌های رتبه‌دار', style: TextStyle(color: Color(0xFFCAC6E9), fontSize: 10)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(30),
                border: Border.all(color: color.withValues(alpha: .5))),
              child: Text(_tierName(tier), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12))),
          ]),
          const SizedBox(height: 22),
          Text(finished ? 'فصل به پایان رسیده' : 'برای صعود به لیگ بالاتر بجنگ!',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text('هر دوئل رتبه‌دار، یک قدم نزدیک‌تر به قهرمانی',
            style: TextStyle(color: Color(0xFFD0CDE8), fontSize: 11)),
          const SizedBox(height: 19),
          Row(children: [
            const Icon(Icons.calendar_month_rounded, size: 15, color: Color(0xFFBFC2D8)),
            const SizedBox(width: 7),
            Text('${_date(season['starts_at'])} تا ${_date(season['ends_at'])}',
              style: const TextStyle(color: Color(0xFFBFC2D8), fontSize: 10)),
            const Spacer(),
            if (!finished) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(20)),
              child: Text(days == 0 ? 'روز پایانی' : '${_digits(days)} روز باقی‌مانده',
                style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 10))),
          ]),
        ]),
      ]),
    );
  }


  Future<void> _claimSeasonReward(int points) async {
    final season = _data?['season'];
    final seasonId = season is Map ? season['id']?.toString() : null;
    if (seasonId == null || _claimingMilestones.contains(points)) return;
    setState(() => _claimingMilestones.add(points));
    try {
      final result = await _db.rpc('claim_season_reward', params: {
        'p_season_id': seasonId,
        'p_milestone_points': points,
      });
      if (!mounted) return;
      final reward = Map<String, dynamic>.from(result as Map);
      final coins = (reward['coins'] as num?)?.toInt() ?? 0;
      final gems = (reward['gems'] as num?)?.toInt() ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('جایزه دریافت شد: ${_digits(coins)} سکه${gems > 0 ? ' و ${_digits(gems)} الماس' : ''}'),
      ));
      await _load(seasonId: _selectedSeasonId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('دریافت جایزه انجام نشد. ممکن است قبلاً دریافت شده باشد.'),
      ));
    } finally {
      if (mounted) setState(() => _claimingMilestones.remove(points));
    }
  }

  Widget _seasonRewardPath() {
    final track = _rewardTrack;
    if (track == null) return const SizedBox.shrink();
    final points = (track['points'] as num?)?.toInt() ?? 0;
    final milestones = track['milestones'] is List ? List<dynamic>.from(track['milestones']) : <dynamic>[];
    final claimed = track['claimed'] is Map ? Map<String, dynamic>.from(track['claimed']) : <String, dynamic>{};
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.accent.withValues(alpha: .24))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.route_rounded, color: AppTheme.accent, size: 22),
          const SizedBox(width: 8),
          const Expanded(child: Text('مسیر پاداش فصل', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
          Text('${_digits(points)} امتیاز', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 11)),
        ]),
        const SizedBox(height: 7),
        const Text('با پیروزی در دوئل‌های رتبه‌دار امتیاز جمع کن و جایزه هر ایستگاه را جداگانه بگیر.',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.6)),
        const SizedBox(height: 13),
        for (final raw in milestones)
          if (raw is Map)
            Builder(builder: (context) {
              final item = Map<String, dynamic>.from(raw);
              final requiredPoints = (item['points'] as num?)?.toInt() ?? 0;
              final coins = (item['coins'] as num?)?.toInt() ?? 0;
              final gems = (item['gems'] as num?)?.toInt() ?? 0;
              final isClaimed = claimed[requiredPoints.toString()] == true;
              final unlocked = points >= requiredPoints;
              final busy = _claimingMilestones.contains(requiredPoints);
              final color = isClaimed ? const Color(0xFF55C995) : unlocked ? AppTheme.accent : AppTheme.textMuted;
              return Container(
                margin: const EdgeInsets.only(top: 7),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                decoration: BoxDecoration(color: color.withValues(alpha: .055), borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: color.withValues(alpha: .24))),
                child: Row(children: [
                  Icon(isClaimed ? Icons.check_circle_rounded : unlocked ? Icons.card_giftcard_rounded : Icons.lock_outline_rounded,
                    color: color, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_digits(requiredPoints)} امتیاز فصل', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                    Text('${_digits(coins)} سکه${gems > 0 ? ' و ${_digits(gems)} الماس' : ''}',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                  ])),
                  if (isClaimed)
                    const Text('دریافت شد', style: TextStyle(color: Color(0xFF55C995), fontSize: 10, fontWeight: FontWeight.bold))
                  else if (unlocked)
                    SizedBox(height: 34, child: FilledButton(
                      onPressed: busy ? null : () => _claimSeasonReward(requiredPoints),
                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                      child: busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('دریافت', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                    ))
                  else
                    Text('${_digits((requiredPoints - points).clamp(0, requiredPoints))} مانده',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                ]),
              );
            }),
      ]),
    );
  }

  Widget _leaderboard(List<dynamic> rows, int? myRank) {
    if (rows.isEmpty) return const Card(child: Padding(
      padding: EdgeInsets.all(22), child: Center(child: Text('هنوز امتیازی در این فصل ثبت نشده است.')),
    ));
    return Column(children: [
      for (final raw in rows)
        Builder(builder: (context) {
          final p = Map<String, dynamic>.from(raw as Map);
          final rank = p['rank_no'] as int? ?? 0;
          final tier = p['league_tier']?.toString() ?? 'bronze';
          final isMe = p['user_id'] == _db.auth.currentUser?.id;
          return Card(
            color: isMe ? AppTheme.primary.withValues(alpha: .15) : null,
            child: ListTile(
              onTap: isMe ? null : () => context.push('/player/${p['user_id']}'),
              leading: SizedBox(width: 57, child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 24, child: Text(_digits(rank), textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, color: rank <= 3 ? AppTheme.accent : AppTheme.textMuted))),
                const SizedBox(width: 5), _avatar(p),
              ])),
              title: ShamsName(name:isMe ? '${p['display_name'] ?? 'بازیکن'} (تو)' : p['display_name']?.toString() ?? 'بازیکن',equipped:_profileShams[p['user_id']?.toString()] == true,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              subtitle: Row(children: [
                Icon(_tierIcon(tier), size: 13, color: _tierColor(tier)),
                const SizedBox(width: 4),
                Text(_tierName(tier), style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                const SizedBox(width: 9),
                Text('${_digits(p['wins'])} برد', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
              ]),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_digits(p['points']), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accent, fontSize: 17)),
                const Text('امتیاز لیگ', style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
              ]),
            ),
          );
        }),
      if (myRank != null && myRank > rows.length)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('رتبه تو: ${_digits(myRank)}',
          style: const TextStyle(color: AppTheme.accent))),
    ]);
  }

  Widget _history(List<dynamic> seasons, String currentId) {
    final old = seasons.where((raw) => (raw as Map)['id'] != currentId).toList();
    final showCurrent = _selectedSeasonId != null && _selectedSeasonId != currentId;
    if (old.isEmpty && !showCurrent) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 22),
      const Text('فصل‌های گذشته', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      const SizedBox(height: 9),
      SizedBox(height: 44, child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (showCurrent) Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.tonal(onPressed: () => _load(), child: const Text('بازگشت به فصل جاری')),
          ),
          for (final raw in old) Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: OutlinedButton(
              onPressed: () {
                _load(seasonId: raw['id']?.toString());
              },
              child: Text(raw['title_fa']?.toString() ?? 'فصل گذشته'),
            ),
          ),
        ],
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final season = d?['season'] is Map ? Map<String, dynamic>.from(d!['season'] as Map) : null;
    final league = d?['my_league'] is Map ? Map<String, dynamic>.from(d!['my_league'] as Map) : <String, dynamic>{};
    final entry = d?['my_entry'] is Map ? Map<String, dynamic>.from(d!['my_entry'] as Map) : <String, dynamic>{};
    final rows = d?['leaderboard'] is List ? List<dynamic>.from(d!['leaderboard'] as List) : <dynamic>[];
    final recent = d?['recent_seasons'] is List ? List<dynamic>.from(d!['recent_seasons'] as List) : <dynamic>[];
    final currentId = d?['current_season_id']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('فصل و لیگ'),
        actions: [
          IconButton(tooltip: 'تورنمنت‌های حذفی', onPressed: () => context.push('/tournaments'), icon: const Icon(Icons.account_tree_rounded)),
          IconButton(tooltip: 'رویدادهای ویژه', onPressed: () => context.push('/competitive-events'), icon: const Icon(Icons.bolt_rounded)),
          IconButton(tooltip: 'تالار قهرمانان', onPressed: () => context.push('/season-champions'), icon: const Icon(Icons.emoji_events_rounded)),
          IconButton(onPressed: _loading ? null : () => _load(seasonId: _selectedSeasonId), icon: const Icon(Icons.refresh_rounded)),
        ]),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!), TextButton(onPressed: () => _load(seasonId: _selectedSeasonId), child: const Text('تلاش دوباره')),
          ]))
        : season == null ? const Center(child: Text('فصل فعالی پیدا نشد.'))
        : RefreshIndicator(
          onRefresh: () => _load(seasonId: _selectedSeasonId),
          child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            _seasonCard(season, league),
            const SizedBox(height: 10),
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.verified_rounded, color: AppTheme.accent, size: 21),
              const SizedBox(width: 10),
              const Expanded(child: Text('امتیاز لیگ فقط از دوئل سریع رتبه‌دار به دست می‌آید. مسابقات دعوتی دوستانه، اتاق‌های نبرد گروهی و چالش‌های غیرهم‌زمان برای تمرین، XP و مأموریت‌ها باقی می‌مانند و رتبه فصلی را تغییر نمی‌دهند.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7))),
            ]))),
            const SizedBox(height: 14),
            Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 8), child: Row(children: [
              _metric('امتیاز فصل', _digits(entry['points'] ?? 0), Icons.stars_rounded),
              _metric('رتبه', d?['my_rank'] == null ? '—' : _digits(d?['my_rank']), Icons.leaderboard_rounded),
              _metric('برد', _digits(entry['wins'] ?? 0), Icons.emoji_events_outlined),
              _metric('مسابقه رتبه‌دار', _digits(entry['matches_played'] ?? 0), Icons.sports_esports_rounded),
            ]))),
            if ((league['eligible_player_count'] as num? ?? 0) < 10)
              const Padding(padding: EdgeInsets.only(top: 8, bottom: 8), child: Text(
                'تغییر لیگ در پایان فصل با حضور حداقل ۱۰ بازیکن واجد شرایط محاسبه می‌شود. برای ورود به رقابت صعود، دست‌کم ۵ مسابقه رتبه‌دار انجام بده.',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7))),
            const SizedBox(height: 17),
            _seasonRewardPath(),
            const SizedBox(height: 22),
            const Text('جدول رتبه‌بندی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 9),
            _leaderboard(rows, d?['my_rank'] as int?),
            _history(recent, currentId),
            const SizedBox(height: 22),
            const Text(
              'امتیازدهی دوئل سریع رتبه‌دار: برد ۳ امتیاز، مساوی ۱ امتیاز و باخت بدون امتیاز. برای محاسبه صعود یا سقوط، حداقل ۵ مسابقه رتبه‌دار لازم است. جوایز پایان فصل: رتبه اول ۱۰۰۰، رتبه دوم ۵۰۰ و رتبه سوم ۲۵۰ سکه.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
          ]),
        ),
    );
  }
}
