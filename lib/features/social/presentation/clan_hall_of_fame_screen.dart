import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class ClanHallOfFameScreen extends StatefulWidget {
  const ClanHallOfFameScreen({super.key});
  @override
  State<ClanHallOfFameScreen> createState() => _ClanHallOfFameScreenState();
}

class _ClanHallOfFameScreenState extends State<ClanHallOfFameScreen>
    with SingleTickerProviderStateMixin {
  final _db = Supabase.instance.client;
  late final TabController _tabs;
  Map<String, dynamic> _data = {};
  final Map<String, Map<String, dynamic>> _reputations = {};
  bool _loading = true;

  List<Map<String, dynamic>> _rows(Object? value) => value is List
      ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : [];

  Map<String, dynamic> get _summary => _data['summary'] is Map
      ? Map<String, dynamic>.from(_data['summary']) : {};

  String _fa(Object? value) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i = en.indexOf(c);
      return i < 0 ? c : fa[i];
    }).join();
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final value = await _db.rpc('get_clan_hall_of_fame');
      final data = value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
      final rankings = _rows(data['rankings']);
      final ids = rankings.map((r) => r['clan_id']?.toString() ?? '').where((id) => id.isNotEmpty).take(100).toList();
      if (ids.isNotEmpty) {
        try {
          final reputation = await _db.rpc('get_clan_reputation', params: {'p_clan_ids': ids});
          if (reputation is List) {
            for (final row in reputation.whereType<Map>()) {
              final item = Map<String, dynamic>.from(row);
              final id = item['clan_id']?.toString();
              if (id != null) _reputations[id] = item;
            }
          }
        } catch (_) {}
      }
      if (mounted) setState(() => _data = data);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('دریافت تالار افتخارات ممکن نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rankings = _rows(_data['rankings']);
    final records = _rows(_data['records']);
    final myClanId = _data['my_clan_id']?.toString();
    final mine = rankings.where((r) => r['clan_id']?.toString() == myClanId);
    final myRank = mine.isEmpty ? null : rankings.indexOf(mine.first) + 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تالار افتخارات کلن‌ها'),
        actions: [
          IconButton(
            tooltip: 'جام قهرمانی',
            onPressed: () => context.push('/clan-championship'),
            icon: const Icon(Icons.emoji_events_outlined),
          ),
          IconButton(onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded)),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(icon: Icon(Icons.leaderboard_rounded), text: 'رده‌بندی'),
          Tab(icon: Icon(Icons.history_rounded), text: 'سوابق جام‌ها'),
        ]),
      ),
      body: _loading && _data.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _hero(),
                  const SizedBox(height: 12),
                  _summaryCards(),
                  if (myClanId != null) ...[
                    const SizedBox(height: 12),
                    _myClanCard(myRank, mine.isEmpty ? null : mine.first),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    height: MediaQuery.sizeOf(context).height * .60,
                    child: TabBarView(controller: _tabs, children: [
                      _rankingList(rankings),
                      _historyList(records),
                    ]),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _hero() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xFF7154A8), Color(0xFF302744), Color(0xFF171D30)],
      ),
      border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .35)),
    ),
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.military_tech_rounded, color: Color(0xFFFFD166), size: 36),
        SizedBox(width: 10),
        Expanded(child: Text('نام‌هایی که در تاریخ آرنا ماندگار شدند',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
      ]),
      SizedBox(height: 9),
      Text('قهرمانان و نایب‌قهرمانان جام‌های کلنی، اینجا برای همیشه ثبت می‌شوند.',
        style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7)),
    ]),
  );

  Widget _summaryCards() => Row(children: [
    Expanded(child: _metric('دوره‌های پایان‌یافته',
        _fa(_summary['completed_championships']), Icons.flag_rounded)),
    const SizedBox(width: 7),
    Expanded(child: _metric('کلن‌های قهرمان',
        _fa(_summary['champion_clans']), Icons.workspace_premium_rounded)),
    const SizedBox(width: 7),
    Expanded(child: _metric('افتخارات ثبت‌شده',
        _fa(_summary['honor_records']), Icons.stars_rounded)),
  ]);

  Widget _metric(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
    decoration: BoxDecoration(color: AppTheme.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppTheme.primary.withValues(alpha: .25))),
    child: Column(children: [
      Icon(icon, color: const Color(0xFFFFD166), size: 19),
      const SizedBox(height: 5),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
      Text(label, textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
    ]),
  );

  Widget _myClanCard(int? rank, Map<String, dynamic>? clan) {
    final wins = clan?['championships_won'] ?? _summary['my_clan_championships'] ?? 0;
    final runners = clan?['runner_up_count'] ?? _summary['my_clan_runner_ups'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: const Color(0xFF8061C9).withValues(alpha: .12),
        border: Border.all(color: const Color(0xFFB69AFF).withValues(alpha: .32)),
      ),
      child: Row(children: [
        const Icon(Icons.shield_moon_rounded, color: Color(0xFFFFD166), size: 27),
        const SizedBox(width: 9),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('کارنامه کلن شما', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(rank == null ? 'هنوز افتخاری ثبت نشده است.' :
            'رتبه ' + _fa(rank) + ' در تالار افتخارات',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_fa(wins) + ' قهرمانی',
            style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: 11)),
          Text(_fa(runners) + ' نایب‌قهرمانی',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        ]),
      ]),
    );
  }

  Widget _rankingList(List<Map<String, dynamic>> rankings) {
    if (rankings.isEmpty) return _empty(
      'هنوز جامی به پایان نرسیده است.',
      'پس از برگزاری نخستین فینال، کلن‌های برتر در این جدول قرار می‌گیرند.');
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 12), children: [
      if (rankings.length >= 3) _podium(rankings.take(3).toList()),
      const SizedBox(height: 10),
      ...rankings.asMap().entries.map((e) => _rankTile(e.key + 1, e.value)),
      const SizedBox(height: 8),
      const Text('هر قهرمانی ۳ امتیاز و هر نایب‌قهرمانی ۱ امتیاز دارد.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
    ]);
  }

  Widget _podium(List<Map<String, dynamic>> top) {
    final clans = [top[1], top[0], top[2]];
    const colors = [Color(0xFFB8C2D3), Color(0xFFFFD166), Color(0xFFCD8B58)];
    const heights = [88.0, 112.0, 78.0];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < 3; i++)
        Expanded(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(children: [
            Icon(Icons.shield_rounded, color: colors[i], size: i == 1 ? 30 : 24),
            const SizedBox(height: 4),
            Text(clans[i]['clan_name'].toString(), maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
            Text('[' + clans[i]['clan_tag'].toString() + ']',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
            const SizedBox(height: 5),
            Container(height: heights[i], alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                gradient: LinearGradient(begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [colors[i].withValues(alpha: .35), colors[i].withValues(alpha: .07)]),
                border: Border.all(color: colors[i].withValues(alpha: .3))),
              child: Text(_fa(i == 1 ? 1 : i == 0 ? 2 : 3),
                style: TextStyle(color: colors[i], fontSize: 22, fontWeight: FontWeight.w900))),
            const SizedBox(height: 4),
            Text(_fa(clans[i]['championships_won']) + ' قهرمانی',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
          ]),
        )),
    ]);
  }

  Color _tierColor(String? tier) => switch (tier) {
    'silver' => const Color(0xFFB8C5D6), 'gold' => const Color(0xFFFFC857),
    'platinum' => const Color(0xFF71D2D1), 'diamond' => const Color(0xFF8C9EFF),
    'legendary' => const Color(0xFFFF7AD9), _ => const Color(0xFFCD8A58),
  };

  Widget _tierChip(Object? clanId) {
    final r = clanId == null ? null : _reputations[clanId.toString()];
    if (r == null) return const SizedBox.shrink();
    final color = _tierColor(r['tier']?.toString());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withValues(alpha: .35))),
      child: Text('${r['tier_label']} • ${_fa(r['reputation_points'])} اعتبار',
        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
    );
  }

  Widget _rankTile(int rank, Map<String, dynamic> clan) {
    final color = rank == 1 ? const Color(0xFFFFD166)
      : rank == 2 ? const Color(0xFFB8C2D3)
      : rank == 3 ? const Color(0xFFCD8B58) : AppTheme.textMuted;
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      color: clan['is_my_clan'] == true ? const Color(0xFF49366F).withValues(alpha: .35) : null,
      child: ListTile(
        leading: CircleAvatar(radius: 19, backgroundColor: color.withValues(alpha: .14),
          child: Text(_fa(rank), style: TextStyle(color: color, fontWeight: FontWeight.w900))),
        title: Text(clan['clan_name'].toString() + ' [' + clan['clan_tag'].toString() + ']',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_fa(clan['championships_won']) + ' قهرمانی  •  ' +
            _fa(clan['runner_up_count']) + ' نایب‌قهرمانی',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          const SizedBox(height: 4),
          _tierChip(clan['clan_id']),
        ]),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(_fa(clan['total_points']), style: TextStyle(color: color,
            fontWeight: FontWeight.w900, fontSize: 17)),
          const Text('امتیاز', style: TextStyle(color: AppTheme.textMuted, fontSize: 9)),
        ]),
      ),
    );
  }

  Widget _historyList(List<Map<String, dynamic>> records) {
    if (records.isEmpty) return _empty(
      'هنوز سابقه‌ای برای نمایش وجود ندارد.',
      'نتایج هر دوره پس از پایان فینال به‌صورت خودکار اینجا ثبت می‌شوند.');
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 12),
      children: records.map(_historyTile).toList());
  }

  Widget _historyTile(Map<String, dynamic> record) {
    final champion = (record['placement'] as num?)?.toInt() == 1;
    final color = champion ? const Color(0xFFFFD166) : const Color(0xFFB8C2D3);
    final date = DateTime.tryParse(record['awarded_at']?.toString() ?? '');
    final dateLabel = date == null ? 'تاریخ نامشخص' :
      _fa(date.toLocal().year) + '/' + _fa(date.toLocal().month) + '/' + _fa(date.toLocal().day);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: record['is_my_clan'] == true ? const Color(0xFF49366F).withValues(alpha: .28) : null,
      child: ListTile(
        leading: Icon(champion ? Icons.emoji_events_rounded : Icons.military_tech_rounded,
          color: color, size: 28),
        title: Text(record['clan_name'].toString() + ' [' + record['clan_tag'].toString() + ']',
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
        subtitle: Text(record['championship_title'].toString() + '  •  ' + dateLabel,
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        trailing: Text(champion ? 'قهرمان' : 'نایب‌قهرمان',
          style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 10)),
      ),
    );
  }

  Widget _empty(String title, String subtitle) => Center(child: Container(
    margin: const EdgeInsets.only(top: 20), padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
    child: Column(children: [
      const Icon(Icons.emoji_events_outlined, color: Color(0xFFFFD166), size: 35),
      const SizedBox(height: 9),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.6)),
    ]),
  ));
}
