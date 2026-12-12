// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class SeasonLeagueScreen extends StatefulWidget {
  const SeasonLeagueScreen({super.key});
  @override
  State<SeasonLeagueScreen> createState() => _SeasonLeagueScreenState();
}

class _SeasonLeagueScreenState extends State<SeasonLeagueScreen> {
  final _db = Supabase.instance.client;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String? _selectedSeasonId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? seasonId}) async {
    setState(() { _loading = true; _error = null; _selectedSeasonId = seasonId; });
    try {
      final result = await _db.rpc('get_season_overview', params: {'p_season_id': seasonId});
      if (!mounted) return;
      setState(() { _data = Map<String, dynamic>.from(result as Map); _loading = false; });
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
    return CircleAvatar(
      radius: 21,
      backgroundColor: AppTheme.primary.withValues(alpha: .2),
      backgroundImage: url == null ? null : NetworkImage(url),
      child: url == null ? const Icon(Icons.person_rounded) : null,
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
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [AppTheme.primary.withValues(alpha: .38), AppTheme.surface],
        ),
        border: Border.all(color: AppTheme.primary.withValues(alpha: .4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.emoji_events_rounded, color: AppTheme.accent, size: 28),
          const SizedBox(width: 9),
          Expanded(child: Text(season['title_fa']?.toString() ?? 'فصل رقابتی',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: _tierColor(tier).withValues(alpha: .16), borderRadius: BorderRadius.circular(30)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_tierIcon(tier), color: _tierColor(tier), size: 17),
              const SizedBox(width: 5),
              Text(_tierName(tier), style: TextStyle(color: _tierColor(tier), fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Text(finished ? 'این فصل به پایان رسیده است.' : 'برای صعود به لیگ بالاتر، در مسابقات رتبه‌دار شرکت کن.',
          style: const TextStyle(color: AppTheme.textMuted, height: 1.7)),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.calendar_today_rounded, size: 14, color: AppTheme.textMuted),
          const SizedBox(width: 7),
          Text('${_date(season['starts_at'])} تا ${_date(season['ends_at'])}',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          const Spacer(),
          if (!finished) Text(days == 0 ? 'روز پایانی' : '${_digits(days)} روز باقی‌مانده',
            style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 11)),
        ]),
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
              title: Text(isMe ? '${p['display_name'] ?? 'بازیکن'} (تو)' : p['display_name']?.toString() ?? 'بازیکن',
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
                final item = Map<String, dynamic>.from(raw as Map);
                _load(seasonId: item['id']?.toString());
              },
              child: Text(Map<String, dynamic>.from(raw as Map)['title_fa']?.toString() ?? 'فصل گذشته'),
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
        actions: [IconButton(onPressed: _loading ? null : () => _load(seasonId: _selectedSeasonId), icon: const Icon(Icons.refresh_rounded))]),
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
