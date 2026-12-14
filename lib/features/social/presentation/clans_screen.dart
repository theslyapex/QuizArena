// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/cosmetic_showcase.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';

class ClansScreen extends StatefulWidget {
  const ClansScreen({super.key});
  @override
  State<ClansScreen> createState() => _ClansScreenState();
}

class _ClansScreenState extends State<ClansScreen> with SingleTickerProviderStateMixin {
  final _db = Supabase.instance.client;
  late final TabController _tabs;
  Map<String, dynamic> _hub = {};
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _teamMatches = [];
  List<Map<String, dynamic>> _hallRankings = [];
  final Map<String, Map<String, dynamic>> _reputations = {};
  List<Map<String, dynamic>> _clanBadges = [];
  int _unlockedClanBadges = 0;
  int _totalClanBadges = 0;
  Map<String, dynamic> _clanStore = {};
  final Map<String, Map<String, dynamic>> _publicClanLooks = {};
  final Map<String, bool> _memberShams = {};
  final _search = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _load();
    _searchClans('');
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  String _fa(Object? value) {
    const en = '0123456789';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i = en.indexOf(c);
      return i < 0 ? c : fa[i];
    }).join();
  }

  List<Map<String, dynamic>> _rows(Object? value) =>
      value is List ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final value = await _db.rpc('get_clan_hub');
      final teamMatches = await _db.rpc('get_my_clan_team_matches');
      dynamic badges;
      dynamic store;
      try { badges = await _db.rpc('get_my_clan_badges'); } catch (_) {}
      try { store = await _db.rpc('get_clan_store'); } catch (_) {}
      dynamic hall;
      try { hall = await _db.rpc('get_clan_hall_of_fame'); } catch (_) {}
      final hubMap = value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
      final clanIds = <String>{};
      final members = _rows(hubMap['members']);
      final memberIds = members.map((m) => m['user_id']?.toString() ?? '').where((id) => id.isNotEmpty).toSet().toList();
      final memberShams = await Future.wait(memberIds.map((id) async {
        try {
          final cosmetics = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams');
        } catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      _memberShams..clear()..addEntries(memberShams);
      final myClanId = (hubMap['my_clan'] as Map?)?['id']?.toString();
      if (myClanId != null) clanIds.add(myClanId);
      for (final row in _rows(hubMap['leaderboard'])) { if (row['clan_id'] != null) clanIds.add(row['clan_id'].toString()); }
      for (final match in _rows(teamMatches)) {
        if (match['clan_a_id'] != null) clanIds.add(match['clan_a_id'].toString());
        if (match['clan_b_id'] != null) clanIds.add(match['clan_b_id'].toString());
      }
      await _fetchReputations(clanIds.toList());
      await _fetchPublicClanLooks(clanIds.toList());
      if (mounted) setState(() {
        _hub = hubMap;
        _teamMatches = _rows(teamMatches);
        _clanBadges = _rows(badges is Map ? badges['badges'] : null);
        _unlockedClanBadges = (badges is Map ? badges['unlocked_count'] as num? : null)?.toInt() ?? 0;
        _totalClanBadges = (badges is Map ? badges['total_count'] as num? : null)?.toInt() ?? 0;
        _clanStore = store is Map ? Map<String, dynamic>.from(store) : {};
        _hallRankings = _rows(hall is Map ? hall['rankings'] : null);
      });
    } catch (_) {
      if (mounted) _toast('دریافت اطلاعات کلن‌ها ناموفق بود.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _searchClans(String query) async {
    if (mounted) setState(() => _searching = true);
    try {
      final value = await _db.rpc('search_clans', params: {'p_query': query.trim()});
      final rows = _rows(value);
      final ids = rows.map((e) => e['id']?.toString() ?? '').where((e) => e.isNotEmpty).toList();
      await _fetchReputations(ids);
      await _fetchPublicClanLooks(ids);
      if (mounted) setState(() => _results = rows);
    } catch (_) {
      if (mounted) _toast('جست‌وجوی کلن‌ها انجام نشد.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _fetchPublicClanLooks(List<String> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return;
    try {
      final result = await _db.rpc('get_public_clan_cosmetics', params: {'p_clan_ids': unique});
      if (result is List) {
        for (final row in result.whereType<Map>()) {
          final item = Map<String, dynamic>.from(row);
          final id = item['clan_id']?.toString();
          if (id != null) _publicClanLooks[id] = item;
        }
      }
    } catch (_) {}
  }

  List<Color> _publicBannerColors(Object? clanId) {
    final key = _publicClanLooks[clanId?.toString()]?['banner_key']?.toString();
    return switch (key) {
      'banner_crimson_dynasty' => [const Color(0xFF8F2638), const Color(0xFF3D1D35)],
      'banner_void_empire' => [const Color(0xFF522B86), const Color(0xFF211A45)],
      'banner_celestial_reign' => [const Color(0xFF78602C), const Color(0xFF343052)],
      _ => [AppTheme.primary.withValues(alpha:.22), AppTheme.surface],
    };
  }

  Widget _publicClanEmblem(Object? clanId, Object? tag, {double size = 43}) {
    final look = _publicClanLooks[clanId?.toString()];
    final flag = look?['flag_key'] != null;
    final frame = look?['member_frame_key']?.toString();
    final color = frame == 'frame_clan_sovereign' ? const Color(0xFFFFD166) : const Color(0xFFB69AFF);
    return Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        gradient: LinearGradient(colors: _publicBannerColors(clanId)),
        border: Border.all(color: color.withValues(alpha: .55), width: frame == null ? 1 : 2),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (flag) Icon(Icons.flag_rounded, color: const Color(0xFFFFD166), size: size * .27),
        Text(tag?.toString() ?? 'کلن', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: const Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: size * .23)),
      ]),
    );
  }

  Future<void> _fetchReputations(List<String> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return;
    try {
      final result = await _db.rpc('get_clan_reputation', params: {'p_clan_ids': unique});
      if (result is List) {
        for (final row in result.whereType<Map>()) {
          final item = Map<String, dynamic>.from(row);
          final id = item['clan_id']?.toString();
          if (id != null) _reputations[id] = item;
        }
      }
    } catch (_) {}
  }

  Map<String, dynamic>? _reputationFor(Object? clanId) =>
      clanId == null ? null : _reputations[clanId.toString()];

  Color _reputationColor(String? tier) => switch (tier) {
    'silver' => const Color(0xFFB8C5D6), 'gold' => const Color(0xFFFFC857),
    'platinum' => const Color(0xFF71D2D1), 'diamond' => const Color(0xFF8C9EFF),
    'legendary' => const Color(0xFFFF7AD9), _ => const Color(0xFFCD8A58),
  };

  IconData _reputationIcon(String? tier) => switch (tier) {
    'silver' => Icons.military_tech_rounded, 'gold' => Icons.workspace_premium_rounded,
    'platinum' => Icons.shield_rounded, 'diamond' => Icons.diamond_rounded,
    'legendary' => Icons.auto_awesome_rounded, _ => Icons.shield_outlined,
  };

  Widget _reputationBadge(Object? clanId, {bool compact = false}) {
    final reputation = _reputationFor(clanId);
    if (reputation == null) return const SizedBox.shrink();
    final tier = reputation['tier']?.toString() ?? 'bronze';
    final color = _reputationColor(tier);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withValues(alpha: .42))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_reputationIcon(tier), size: compact ? 12 : 14, color: color),
        const SizedBox(width: 4),
        Text(reputation['tier_label']?.toString() ?? 'برنزی',
          style: TextStyle(color: color, fontSize: compact ? 9 : 10, fontWeight: FontWeight.w900)),
        const SizedBox(width: 5),
        Text(_fa(reputation['reputation_points']) + ' امتیاز',
          style: TextStyle(color: color.withValues(alpha: .9), fontSize: compact ? 8 : 9, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _reputationProgress(Object? clanId) {
    final r = _reputationFor(clanId);
    if (r == null) return const SizedBox.shrink();
    final points = (r['reputation_points'] as num?)?.toDouble() ?? 0;
    final next = (r['next_threshold'] as num?)?.toDouble();
    final floor = switch (r['tier']?.toString()) {
      'silver' => 100.0, 'gold' => 300.0, 'platinum' => 700.0,
      'diamond' => 1500.0, 'legendary' => 3000.0, _ => 0.0,
    };
    final progress = next == null ? 1.0 : ((points - floor) / (next - floor)).clamp(0.0, 1.0).toDouble();
    final color = _reputationColor(r['tier']?.toString());
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(next == null ? 'بالاترین سطح اعتبار' : 'تا سطح بعدی: ' + _fa(r['points_to_next']) + ' امتیاز',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
          const Spacer(),
          Text('رتبه ' + _fa(r['rank']), style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
          value: progress, minHeight: 6, backgroundColor: Colors.white.withValues(alpha: .08),
          valueColor: AlwaysStoppedAnimation<Color>(color),
        )),
      ]),
    );
  }

  void _toast(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _act(String key, Future<void> Function() action, {String? success}) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await action();
      if (success != null) _toast(success);
      await _load();
      await _searchClans(_search.text);
    } catch (e) {
      final raw = e.toString().toLowerCase();
      final message = raw.contains('already belong') || raw.contains('current clan')
          ? 'ابتدا باید از کلن فعلی خارج شوی.'
          : raw.contains('full') ? 'ظرفیت کلن تکمیل است.'
          : raw.contains('invite-only') ? 'این کلن فقط با دعوت عضو می‌پذیرد.'
          : raw.contains('insufficient') ? 'موجودی کافی نیست.'
          : 'عملیات انجام نشد. شرایط و دسترسی خود را بررسی کن.';
      _toast(message);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _createClan() async {
    final name = TextEditingController();
    final tag = TextEditingController();
    final description = TextEditingController();
    var open = true;
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialog) => AlertDialog(
        title: const Text('ساخت کلن جدید'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: 24, decoration: const InputDecoration(labelText: 'نام کلن')),
          TextField(controller: tag, maxLength: 5, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'تگ کلن، ۳ تا ۵ حرف یا عدد')),
          TextField(controller: description, maxLength: 240, maxLines: 3, decoration: const InputDecoration(labelText: 'معرفی کلن')),
          SwitchListTile(value: open, onChanged: (v) => setDialog(() => open = v), title: const Text('پذیرش درخواست عضویت'), contentPadding: EdgeInsets.zero),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ساخت کلن')),
        ],
      ),
    ));
    if (ok == true) {
      await _act('create', () async {
        await _db.rpc('create_clan', params: {
          'p_name': name.text.trim(), 'p_tag': tag.text.trim().toUpperCase(),
          'p_description': description.text.trim(), 'p_is_open': open,
        });
      }, success: 'کلن با موفقیت ساخته شد.');
    }
    name.dispose(); tag.dispose(); description.dispose();
  }

  Future<void> _invitePlayer() async {
    final username = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('دعوت بازیکن به کلن'),
      content: TextField(controller: username, decoration: const InputDecoration(labelText: 'نام کاربری بازیکن', prefixText: '@')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ارسال دعوت'))],
    ));
    if (ok == true && username.text.trim().isNotEmpty) {
      await _act('invite', () async { await _db.rpc('invite_clan_player', params: {'p_username': username.text.trim().replaceFirst(RegExp(r'^@'), '')}); }, success: 'دعوت برای بازیکن ارسال شد.');
    }
    username.dispose();
  }

  Future<void> _createTeamMatch(String challengeId) async {
    await _act('team-match-create-$challengeId', () async {
      final result = await _db.rpc('create_clan_team_match', params: {'p_challenge_id': challengeId});
      if (result is Map && result['match_id'] != null && mounted) {
        context.push('/match/${result['match_id']}');
      }
    }, success: 'اتاق مسابقه تیمی ساخته شد.');
  }

  Future<void> _joinTeamMatch(String matchId) async {
    await _act('team-match-join-$matchId', () async {
      await _db.rpc('join_clan_team_match', params: {'p_match_id': matchId});
      if (mounted) context.push('/match/$matchId');
    }, success: 'به ترکیب مسابقه پیوستی.');
  }

  Future<void> _challenge(Map<String, dynamic> clan) async {
    await _act('challenge-${clan['id']}', () async {
      await _db.rpc('create_clan_challenge', params: {'p_opponent_clan_id': clan['id']});
    }, success: 'درخواست رقابت برای کلن ارسال شد.');
  }

  Map<String, dynamic>? get _myClan => _hub['my_clan'] is Map ? Map<String, dynamic>.from(_hub['my_clan']) : null;

  String? get _equippedClanMemberFrameKey {
    final loadout = _clanStore['loadout'];
    final fromLoadout = loadout is Map ? loadout['member_frame_key']?.toString() : null;
    if (fromLoadout != null && fromLoadout.isNotEmpty) return fromLoadout;
    final clanId = _myClan?['id']?.toString();
    final fromPublicLook = _publicClanLooks[clanId]?['member_frame_key']?.toString();
    if (fromPublicLook != null && fromPublicLook.isNotEmpty) return fromPublicLook;
    for (final item in _rows(_clanStore['items'])) {
      if (item['slot'] == 'member_frame' && item['equipped'] == true) {
        return item['item_key']?.toString();
      }
    }
    return null;
  }

  bool get _canManage => ['leader', 'officer', 'owner'].contains(_myClan?['role']);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('کلن‌ها و رقابت تیمی'),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(icon: Icon(Icons.shield_rounded), text: 'کلن من'),
          Tab(icon: Icon(Icons.explore_rounded), text: 'کشف کلن‌ها'),
          Tab(icon: Icon(Icons.leaderboard_rounded), text: 'رتبه‌بندی'),
        ]),
      ),
      body: _loading && _hub.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(controller: _tabs, children: [_myClanTab(), _discoverTab(), _leaderboardTab()]),
    );
  }

  Widget _myClanTab() {
    final clan = _myClan;
    if (clan == null) {
      final invitations = _rows(_hub['invitations']);
      return ListView(padding: const EdgeInsets.all(18), children: [
        _hero('تنها بازی نکن؛ با قدرت یک تیم بجنگ.', 'کلن بساز، دوستانت را جمع کن و امتیازهای رقابتی کسب کن.', Icons.groups_rounded),
        const SizedBox(height: 18),
        _actionCard('ساخت کلن', 'نام و تگ اختصاصی خودت را انتخاب کن.', Icons.add_moderator_rounded, _createClan),
        const SizedBox(height: 10),
        _actionCard('تالار افتخارات کلن‌ها', 'قهرمانان و پرافتخارترین کلن‌های آرنا را ببین.', Icons.military_tech_rounded, () => context.push('/clan-hall-of-fame')),
        if (invitations.isNotEmpty) ...[
          const SizedBox(height: 18),
          _sectionTitle('دعوت‌نامه‌های دریافتی', _fa(invitations.length)),
          ...invitations.map(_invitationTile),
        ],
        const SizedBox(height: 10),
        _actionCard('پیوستن به کلن', 'از بخش کشف کلن‌ها درخواست عضویت بفرست.', Icons.travel_explore_rounded, () => _tabs.animateTo(1)),
      ]);
    }
    final members = _rows(_hub['members']);
    final requests = _rows(_hub['join_requests']);
    final challenges = _rows(_hub['challenges']);
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
      _clanHero(clan),
      const SizedBox(height: 12),
      _actionCard('گفت‌وگوی اختصاصی کلن', 'با اعضا صحبت کن، هماهنگ شو و پیام‌ها را زنده دریافت کن.', Icons.forum_rounded,
        () => context.push('/clan-chat/${clan['id']}?name=${Uri.encodeComponent(clan['name']?.toString() ?? 'کلن')}&tag=${Uri.encodeComponent(clan['tag']?.toString() ?? '')}')),
      const SizedBox(height: 14),
      _clanBadgeSection(),
      const SizedBox(height: 12),
      _clanStoreSection(),
      const SizedBox(height: 12),
      _actionCard('تالار افتخارات کلن‌ها', 'رتبه و سابقه قهرمانی کلن‌ها را دنبال کن.', Icons.military_tech_rounded, () => context.push('/clan-hall-of-fame')),
      const SizedBox(height: 10),
      _actionCard('جام قهرمانی کلن‌ها', 'در جام حذفی ۸ کلنی شرکت کن و برای عنوان قهرمانی بجنگ.', Icons.emoji_events_rounded, () => context.push('/clan-championship')),
      if (_canManage) Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton.icon(onPressed: _invitePlayer, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('دعوت بازیکن به کلن'))),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _metric('امتیاز این هفته', _fa(clan['week_points']), Icons.bolt_rounded)),
        const SizedBox(width: 8),
        Expanded(child: _metric('بردهای اعضا', _fa(clan['week_wins']), Icons.emoji_events_rounded)),
        const SizedBox(width: 8),
        Expanded(child: _metric('مسابقه‌ها', _fa(clan['week_matches']), Icons.sports_esports_rounded)),
      ]),
      const SizedBox(height: 18),
      _sectionTitle('اعضای کلن', '${_fa(members.length)} / ${_fa(clan['member_limit'])}'),
      ...members.map(_memberTile),
      if (_canManage && requests.isNotEmpty) ...[
        const SizedBox(height: 18),
        _sectionTitle('درخواست‌های عضویت', _fa(requests.length)),
        ...requests.map(_requestTile),
      ],
      const SizedBox(height: 18),
      _sectionTitle('نبردهای بین کلنی', _fa(challenges.length)),
      if (challenges.isEmpty) const _EmptyHint('هنوز رقابت کلنی ثبت نشده است. از بخش کشف کلن‌ها یک رقیب انتخاب کن.'),
      ...challenges.map(_challengeTile),
      const SizedBox(height: 18),
      _sectionTitle('مسابقات رودررو تیمی', _fa(_teamMatches.length)),
      if (_teamMatches.isEmpty) const _EmptyHint('در هر سمت ۲ تا ۴ بازیکن از دو کلن رقابت می‌کنند.'),
      ..._teamMatches.map(_teamMatchTile),
      const SizedBox(height: 18),
      if (_myClan?['role'] == 'leader')
        OutlinedButton.icon(onPressed: _transferLeadership, icon: const Icon(Icons.swap_horiz_rounded), label: const Text('انتقال رهبری کلن')),
      OutlinedButton.icon(onPressed: _leaveClan, icon: const Icon(Icons.logout_rounded), label: const Text('خروج از کلن')),
    ]));
  }

  Widget _discoverTab() => Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: TextField(
      controller: _search, onChanged: (v) => _searchClans(v),
      decoration: InputDecoration(hintText: 'جست‌وجوی نام یا تگ کلن', prefixIcon: const Icon(Icons.search_rounded), suffixIcon: _searching ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18,height:18,child:CircularProgressIndicator(strokeWidth:2))) : null),
    )),
    Expanded(child: RefreshIndicator(onRefresh: () => _searchClans(_search.text), child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 18), children: [
      _actionCard('ساخت کلن جدید', 'یک جامعه رقابتی برای بازیکنانت بساز.', Icons.add_circle_outline_rounded, _createClan),
      const SizedBox(height: 10),
      if (_results.isEmpty) const _EmptyHint('کلنی با این مشخصات پیدا نشد.'),
      ..._results.map(_discoverCard),
    ]))),
  ]);

  Widget _leaderboardTab() {
    final rows = _rows(_hub['leaderboard']);
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
      _hero('قدرت واقعی در اتحاد است.', 'امتیاز هفتگی کلن‌ها از عملکرد اعضا در دوئل‌های رتبه‌دار محاسبه می‌شود.', Icons.military_tech_rounded),
      const SizedBox(height: 14),
      if (rows.isEmpty) const _EmptyHint('هنوز امتیازی برای جدول ثبت نشده است.'),
      ...rows.asMap().entries.map((entry) => _leaderRow(entry.key + 1, entry.value)),
    ]));
  }

  List<Color> _bannerColors(String? key) => switch (key) {
    'banner_crimson_dynasty' => [const Color(0xFFB52F43), const Color(0xFF64243F), const Color(0xFF241B32)],
    'banner_void_empire' => [const Color(0xFF7545B8), const Color(0xFF35205F), const Color(0xFF15172D)],
    'banner_celestial_reign' => [const Color(0xFFB28A39), const Color(0xFF65518B), const Color(0xFF20243E)],
    _ => [const Color(0xFF59438F), const Color(0xFF25233F), const Color(0xFF171D30)],
  };

  Widget _clanBannerVisual({
    required Object? clanId,
    required Object? name,
    required Object? tag,
    double height = 88,
    bool own = false,
  }) {
    final look = own ? (_clanStore['loadout'] as Map?) : _publicClanLooks[clanId?.toString()];
    final key = look?['banner_key']?.toString();
    final colors = _bannerColors(key);
    final accent = key == 'banner_crimson_dynasty'
        ? const Color(0xFFFFC56B)
        : key == 'banner_void_empire'
            ? const Color(0xFFC6A5FF)
            : key == 'banner_celestial_reign'
                ? const Color(0xFFFFE39A)
                : const Color(0xFFB69AFF);
    final emblem = switch (key) {
      'banner_crimson_dynasty' => Icons.shield_rounded,
      'banner_void_empire' => Icons.auto_awesome_rounded,
      'banner_celestial_reign' => Icons.wb_twilight_rounded,
      _ => Icons.flag_rounded,
    };
    final compact = height < 50;
    final emblemWidth = compact ? height * 1.35 : height * .88;
    return ClipRRect(
      borderRadius: BorderRadius.circular(compact ? 9 : 15),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: colors),
          border: Border.all(color: accent.withValues(alpha: .55)),
        ),
        child: Stack(fit: StackFit.expand, children: [
          Positioned(left: -height * .2, top: -height * .58,
            child: Container(width: height * 1.55, height: height * 1.55,
              decoration: BoxDecoration(shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: .14), width: 2)))),
          if (compact) ...[
            Align(alignment: Alignment.centerRight,
              child: Padding(padding: const EdgeInsetsDirectional.only(end: 5),
                child: Icon(emblem, size: height * .56, color: accent.withValues(alpha: .9)))),
            Align(alignment: Alignment.centerLeft,
              child: Padding(padding: const EdgeInsetsDirectional.only(start: 5, end: 22),
                child: Text('[${tag?.toString() ?? 'CLAN'}]', maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900,
                    fontSize: height * .27, shadows: const [Shadow(color: Colors.black87, blurRadius: 4)])))),
          ] else ...[
            Positioned(left: 12, right: emblemWidth + 8, top: 8, bottom: 8,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: height >= 100 ? 12 : 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xD9161425),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: .30)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .20), blurRadius: 8)],
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name?.toString() ?? 'کلن', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900,
                        fontSize: height >= 100 ? 16 : 12,
                        shadows: const [Shadow(color: Colors.black, blurRadius: 5, offset: Offset(0, 1))])),
                    const SizedBox(height: 4),
                    Row(children: [
                      Icon(Icons.flag_rounded, size: height >= 100 ? 13 : 11, color: accent),
                      const SizedBox(width: 4),
                      Flexible(child: Text('[${tag?.toString() ?? 'CLAN'}]',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: accent, fontWeight: FontWeight.w900,
                          letterSpacing: 1, fontSize: height >= 100 ? 11 : 9))),
                      if (key != null && height >= 100) ...[
                        const SizedBox(width: 8),
                        Container(width: 4, height: 4,
                          decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                        const SizedBox(width: 5),
                        Text('بنر اختصاصی', style: TextStyle(
                          color: Colors.white.withValues(alpha: .88), fontSize: 9,
                          fontWeight: FontWeight.w700)),
                      ],
                    ]),
                  ]),
              )),
            Positioned(right: 7, top: 0, bottom: 0, width: emblemWidth,
              child: Center(child: Icon(emblem, color: accent, size: height * .43))),
            Positioned(right: emblemWidth + 2, top: height * .18, bottom: height * .18,
              child: Container(width: 1, color: accent.withValues(alpha: .38))),
          ],
        ]),
      ),
    );
  }

  Widget _clanHero(Map<String, dynamic> clan) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      color: AppTheme.surface,
      border: Border.all(color: AppTheme.accent.withValues(alpha: .28)),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .16), blurRadius: 18, offset: const Offset(0, 7))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _clanBannerVisual(clanId: clan['id'], name: clan['name'], tag: clan['tag'], height: 116, own: true),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(clan['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 3),
          Text('نقش شما: ${_role(clan['role'])}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          if ((clan['description'] ?? '').toString().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4),
              child: Text(clan['description'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10))),
        ])),
        if (((_clanStore['loadout'] as Map?)?['flag_key']) != null)
          const Padding(padding: EdgeInsetsDirectional.only(start: 8),
            child: Icon(Icons.flag_rounded, color: Color(0xFFFFD166), size: 25)),
      ]),
      _reputationBadge(clan['id']),
      _reputationProgress(clan['id']),
      _honorBadges(clan),
    ]),
  );

  Map<String, dynamic>? _honorFor(Object? clanId) {
    for (final item in _hallRankings) {
      if (item['clan_id']?.toString() == clanId?.toString()) return item;
    }
    return null;
  }

  Widget _honorBadges(Map<String, dynamic> clan) {
    final honor = _honorFor(clan['id']);
    if (honor == null) return const SizedBox.shrink();
    final wins = (honor['championships_won'] as num?)?.toInt() ?? 0;
    final runners = (honor['runner_up_count'] as num?)?.toInt() ?? 0;
    if (wins == 0 && runners == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Wrap(spacing: 6, runSpacing: 5, children: [
        if (wins > 0) _honorChip('قهرمان ' + _fa(wins) + ' دوره', const Color(0xFFFFD166), Icons.emoji_events_rounded),
        if (runners > 0) _honorChip('نایب‌قهرمان ' + _fa(runners) + ' دوره', const Color(0xFFB8C2D3), Icons.military_tech_rounded),
        _honorChip('رتبه ' + _fa(_hallRankings.indexOf(honor) + 1), AppTheme.accent, Icons.leaderboard_rounded),
      ]),
    );
  }

  Widget _honorChip(String label, Color color, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withValues(alpha: .28))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12, color: color), const SizedBox(width: 4),
      Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
    ]),
  );

  Color _badgeColor(String? rarity) => switch (rarity) {
    'rare' => const Color(0xFF61C6F2),
    'epic' => const Color(0xFFB69AFF),
    'legendary' => const Color(0xFFFFD166),
    _ => const Color(0xFF8FD3A8),
  };

  IconData _badgeIcon(String? key) => switch (key) {
    'sports_kabaddi' => Icons.sports_kabaddi_rounded,
    'military_tech' => Icons.military_tech_rounded,
    'shield' => Icons.shield_rounded,
    'emoji_events' => Icons.emoji_events_rounded,
    'workspace_premium' => Icons.workspace_premium_rounded,
    'crown' => Icons.workspace_premium_rounded,
    'auto_awesome' => Icons.auto_awesome_rounded,
    'groups' => Icons.groups_rounded,
    'diamond' => Icons.diamond_rounded,
    _ => Icons.stars_rounded,
  };

  Widget _clanBadgeSection() {
    final unlocked = _clanBadges.where((b) => b['unlocked'] == true).toList();
    final locked = _clanBadges.where((b) => b['unlocked'] != true).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .22)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.military_tech_rounded, color: Color(0xFFFFD166), size: 20),
          const SizedBox(width: 7),
          const Expanded(child: Text('نشان‌های افتخار کلن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
          Text('${_fa(_unlockedClanBadges)} / ${_fa(_totalClanBadges)}',
            style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: 11)),
        ]),
        const SizedBox(height: 5),
        const Text('این نشان‌ها متعلق به کلن هستند و همه اعضا آن‌ها را در کارت عضویت خود نمایش می‌دهند.',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 9, height: 1.5)),
        const SizedBox(height: 11),
        if (unlocked.isEmpty) const _EmptyHint('هنوز نشانی آزاد نشده است. اولین مسابقه تیمی را کامل کنید.'),
        if (unlocked.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: unlocked.map((b) => _clanBadgeTile(b, compact: false)).toList()),
        if (locked.isNotEmpty) ...[
          const SizedBox(height: 13),
          const Text('نشان‌های قابل کسب', style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w800)),
          const SizedBox(height: 7),
          ...locked.map(_lockedBadgeRow),
        ],
      ]),
    );
  }

  Widget _clanBadgeTile(Map<String, dynamic> badge, {bool compact = false}) {
    final color = _badgeColor(badge['rarity']?.toString());
    return Container(
      width: compact ? null : 145,
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 5 : 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_badgeIcon(badge['icon_key']?.toString()), color: color, size: compact ? 13 : 18),
        const SizedBox(width: 6),
        Flexible(child: Text(badge['title']?.toString() ?? 'نشان کلن',
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: color, fontSize: compact ? 8 : 10, fontWeight: FontWeight.w900))),
      ]),
    );
  }

  Widget _lockedBadgeRow(Map<String, dynamic> badge) {
    final color = _badgeColor(badge['rarity']?.toString());
    final progress = (badge['progress'] as num?)?.toInt() ?? 0;
    final threshold = (badge['threshold'] as num?)?.toInt() ?? 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(children: [
        Icon(_badgeIcon(badge['icon_key']?.toString()), color: color.withValues(alpha: .65), size: 19),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(badge['title']?.toString() ?? '', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
          Text(badge['description']?.toString() ?? '', style: const TextStyle(color: AppTheme.textMuted, fontSize: 8)),
          const SizedBox(height: 4),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(
            value: (progress / threshold).clamp(0.0, 1.0).toDouble(), minHeight: 4,
            backgroundColor: Colors.white.withValues(alpha: .07),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          )),
        ])),
        const SizedBox(width: 7),
        Text('${_fa(progress)}/${_fa(threshold)}',
          style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Color _storeRarityColor(String? rarity) => switch (rarity) {
    'epic' => const Color(0xFFB69AFF),
    'legendary' => const Color(0xFFFFD166),
    _ => const Color(0xFF61C6F2),
  };


  Widget _clanStoreSection() {
    final items = _rows(_clanStore['items']);
    final balance = _clanStore['balance'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF292342), Color(0xFF171D30)]),
        border: Border.all(color: const Color(0xFFB69AFF).withValues(alpha: .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.storefront_rounded, color: Color(0xFFFFD166), size: 21),
          const SizedBox(width: 8),
          const Expanded(child: Text('خزانه و فروشگاه کلن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFFFD166).withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              const Icon(Icons.savings_rounded, color: Color(0xFFFFD166), size: 14),
              const SizedBox(width: 4),
              Text(_fa(balance), style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: 11)),
            ])),
        ]),
        const SizedBox(height: 5),
        const Text('امتیاز خزانه از دستاوردهای رقابتی کلن به دست می‌آید و از اعتبار دائمی کلن جداست.',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 9, height: 1.5)),
        const SizedBox(height: 10),
        if (items.isEmpty) const _EmptyHint('فروشگاه در دسترس نیست. صفحه را تازه‌سازی کن.'),
        ...items.map(_clanStoreItemTile),
        if (!_canManage && items.isNotEmpty)
          const Padding(padding: EdgeInsets.only(top: 5),
            child: Text('خرید و تغییر تجهیزات فقط برای رهبر و افسران کلن فعال است.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 9))),
      ]),
    );
  }

  Widget _clanStoreItemTile(Map<String, dynamic> item) {
    final rarity = item['rarity']?.toString();
    final color = _storeRarityColor(rarity);
    final owned = item['owned'] == true;
    final equipped = item['equipped'] == true;
    final busy = _busy.contains('clan-store-${item['item_key']}');
    final slotLabel = switch (item['slot']) {
      'banner' => 'بنر کلن', 'flag' => 'پرچم کلن',
      'member_frame' => 'قاب اعضا', 'entrance' => 'جلوه ورود',
      _ => 'تزئینات',
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .035),
        borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: .23))),
      child: Row(children: [
        InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => showCosmeticShowcase(context,
            itemKey: item['item_key'].toString(),
            slot: item['slot'].toString(),
            title: item['title']?.toString() ?? 'پیش‌نمایش ظاهر کلن'),
          child: SizedBox(
            width: 104,
            child: CosmeticShowcase(
              itemKey: item['item_key'].toString(),
              slot: item['slot'].toString(),
              height: 82,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item['title']?.toString() ?? '', style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 11)),
          const SizedBox(height: 2),
          Text('$slotLabel • ${item['description'] ?? ''}',
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 8, height: 1.4)),
          const SizedBox(height: 4),
          InkWell(onTap: () => showCosmeticShowcase(context,
            itemKey: item['item_key'].toString(), slot: item['slot'].toString(),
            title: item['title']?.toString() ?? 'پیش‌نمایش ظاهر کلن'),
            child: const Text('مشاهده پیش‌نمایش', style: TextStyle(color: Color(0xFF8FDFFF), fontSize: 8, fontWeight: FontWeight.w800))),
          const SizedBox(height: 4),
          Text(owned ? (equipped ? 'فعال روی کلن' : 'در مالکیت کلن') : '${_fa(item['price_points'])} امتیاز خزانه',
            style: TextStyle(color: owned ? const Color(0xFF8FD3A8) : const Color(0xFFFFD166), fontSize: 9, fontWeight: FontWeight.w800)),
        ])),
        const SizedBox(width: 7),
        if (equipped)
          const Icon(Icons.check_circle_rounded, color: Color(0xFF8FD3A8))
        else if (owned)
          OutlinedButton(
            onPressed: !_canManage || busy ? null : () => _act('clan-store-${item['item_key']}', () async {
              await _db.rpc('equip_clan_store_item', params: {'p_item_key': item['item_key']});
            }, success: 'ظاهر کلن به‌روزرسانی شد.'),
            child: const Text('تجهیز', style: TextStyle(fontSize: 9)))
        else
          FilledButton.tonal(
            onPressed: !_canManage || busy ? null : () => _act('clan-store-${item['item_key']}', () async {
              await _db.rpc('purchase_clan_store_item', params: {'p_item_key': item['item_key']});
            }, success: 'آیتم به خزانه کلن اضافه شد.'),
            child: busy ? const SizedBox(width:14,height:14,child:CircularProgressIndicator(strokeWidth:2))
              : const Text('خرید', style: TextStyle(fontSize: 9))),
      ]),
    );
  }

  Widget _memberTile(Map<String, dynamic> m) {
    final avatarPath = m['avatar_path']?.toString();
    final avatarUrl = avatarPath == null || avatarPath.isEmpty
        ? null
        : avatarPath.startsWith('http')
            ? avatarPath
            : _db.storage.from('avatars').getPublicUrl(avatarPath);
    final displayName = (m['display_name'] ?? m['username'] ?? 'بازیکن').toString();
    final frameKey = _equippedClanMemberFrameKey;
    return Card(
    margin: const EdgeInsets.only(bottom: 7),
    child: ListTile(
      leading: PremiumProfileFrame(
        key: ValueKey('clan-member-frame-${frameKey}-${m['user_id']}'),
        frameKey: frameKey,
        size: 58,
        child: Container(
          color: AppTheme.primary.withValues(alpha: .18),
          alignment: Alignment.center,
          child: avatarUrl == null
              ? Text(displayName.isEmpty ? '؟' : displayName.substring(0, 1).toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))
              : Image.network(
                  avatarUrl,
                  width: 46,
                  height: 46,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Text(
                    displayName.isEmpty ? '؟' : displayName.substring(0, 1).toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                  ),
                ),
        ),
      ),
      title: ShamsName(name:displayName,equipped:_memberShams[m['user_id']?.toString()] == true,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:13)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('@${m['username']??''}  •  سطح ${_fa(m['level'])}',style:const TextStyle(color:AppTheme.textMuted,fontSize:10)),
        if (_clanBadges.any((b) => b['unlocked'] == true)) ...[
          const SizedBox(height: 5),
          Wrap(spacing: 4, runSpacing: 3, children: _clanBadges.where((b) => b['unlocked'] == true).take(2).map((b) => _clanBadgeTile(b, compact: true)).toList()),
        ],
      ]),
      trailing: Text(_role(m['role']),style:const TextStyle(color:AppTheme.accent,fontSize:10,fontWeight:FontWeight.bold)),
    ),
  );
  }

  Widget _invitationTile(Map<String, dynamic> invitation) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      title: Text('${invitation['clan_name']} [${invitation['clan_tag']}]',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      subtitle: const Text('برای عضویت در این کلن دعوت شده‌ای.',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
      trailing: Wrap(spacing: 3, children: [
        IconButton(
          onPressed: () => _act('invite-reject-${invitation['id']}', () async {
            await _db.rpc('respond_clan_invitation', params: {
              'p_invitation_id': invitation['id'], 'p_accept': false,
            });
          }),
          icon: const Icon(Icons.close_rounded, color: Color(0xFFE78383)),
        ),
        IconButton(
          onPressed: () => _act('invite-accept-${invitation['id']}', () async {
            await _db.rpc('respond_clan_invitation', params: {
              'p_invitation_id': invitation['id'], 'p_accept': true,
            });
          }, success: 'به کلن دعوت‌کننده پیوستی.'),
          icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF61D7A1)),
        ),
      ]),
    ),
  );

  Widget _requestTile(Map<String, dynamic> r) => Card(
    margin: const EdgeInsets.only(bottom: 7),
    child: ListTile(
      title: Text((r['display_name']??r['username']??'بازیکن').toString(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.bold)),
      subtitle: Text('@${r['username']??''}',style:const TextStyle(color:AppTheme.textMuted,fontSize:10)),
      trailing: Wrap(spacing:4,children:[
        IconButton(onPressed:()=>_act('approve-${r['id']}',()async{await _db.rpc('review_clan_join_request',params:{'p_request_id':r['id'],'p_approve':true});},success:'عضویت پذیرفته شد.'),icon:const Icon(Icons.check_circle,color:Color(0xFF61D7A1))),
        IconButton(onPressed:()=>_act('reject-${r['id']}',()async{await _db.rpc('review_clan_join_request',params:{'p_request_id':r['id'],'p_approve':false});},success:'درخواست رد شد.'),icon:const Icon(Icons.cancel_outlined,color:Color(0xFFE78383))),
      ]),
    ),
  );

  Widget _challengeTile(Map<String, dynamic> challenge) {
    final myId = _myClan?['id']?.toString();
    final incoming = challenge['opponent_clan_id']?.toString() == myId &&
        challenge['status'] == 'pending';
    final myScore = (challenge['my_score'] as num?)?.toInt() ?? 0;
    final opponentScore = (challenge['opponent_score'] as num?)?.toInt() ?? 0;
    final mineIsChallenger =
        challenge['challenger_clan_id']?.toString() == myId;
    final leftScore = mineIsChallenger ? myScore : opponentScore;
    final rightScore = mineIsChallenger ? opponentScore : myScore;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(
              '${challenge['challenger_name']} [${challenge['challenger_tag']}]',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            )),
            const Text('VS', style: TextStyle(
              color: AppTheme.accent, fontWeight: FontWeight.w900,
            )),
            Expanded(child: Text(
              '${challenge['opponent_name']} [${challenge['opponent_tag']}]',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            )),
          ]),
          const SizedBox(height: 8),
          Text(
            incoming ? 'درخواست رقابت دریافت شده' :
            challenge['status'] == 'active' ? 'رقابت هفتگی فعال' :
            'وضعیت: ${challenge['status']}',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
          ),
          if (challenge['status'] == 'active' || challenge['status'] == 'finished')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${_fa(leftScore)}  :  ${_fa(rightScore)} امتیاز',
                style: const TextStyle(
                  color: Color(0xFFFFD166), fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
          if (challenge['status'] == 'active' && _canManage) Padding(
            padding: const EdgeInsets.only(top: 9),
            child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () => _createTeamMatch(challenge['id'].toString()),
              icon: const Icon(Icons.sports_kabaddi_rounded),
              label: const Text('ساخت اتاق نبرد مستقیم'),
            )),
          ),
          if (incoming) Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () => _act('decline-${challenge['id']}', () async {
                await _db.rpc('respond_clan_challenge', params: {
                  'p_challenge_id': challenge['id'], 'p_accept': false,
                });
              }),
              child: const Text('رد'),
            )),
            const SizedBox(width: 8),
            Expanded(child: FilledButton(
              onPressed: () => _act('accept-${challenge['id']}', () async {
                await _db.rpc('respond_clan_challenge', params: {
                  'p_challenge_id': challenge['id'], 'p_accept': true,
                });
              }, success: 'رقابت ۷ روزه آغاز شد.'),
              child: const Text('پذیرش رقابت'),
            )),
          ]),
        ]),
      ),
    );
  }

  Widget _teamMatchTile(Map<String, dynamic> match) {
    final status = match['status']?.toString() ?? 'waiting';
    final joined = match['my_joined'] == true;
    final myClanId = match['my_clan_id']?.toString();
    final myCount = (match['my_team_count'] as num?)?.toInt() ?? 0;
    final opponentCount = (match['opponent_team_count'] as num?)?.toInt() ?? 0;
    final isA = match['clan_a_id']?.toString() == myClanId;
    final myName = isA ? match['clan_a_name'] : match['clan_b_name'];
    final opponentName = isA ? match['clan_b_name'] : match['clan_a_name'];
    final myTag = isA ? match['clan_a_tag'] : match['clan_b_tag'];
    final opponentTag = isA ? match['clan_b_tag'] : match['clan_a_tag'];
    final opponentClanId = isA ? match['clan_b_id'] : match['clan_a_id'];
    final myScore = isA ? match['clan_a_score'] : match['clan_b_score'];
    final opponentScore = isA ? match['clan_b_score'] : match['clan_a_score'];
    final matchId = match['match_id'].toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(children: [
          Row(children: [
            Expanded(child: Row(children: [
              SizedBox(width: 78, child: _clanBannerVisual(
                clanId: myClanId, name: myName, tag: myTag, height: 48)),
              const SizedBox(width: 6),
              Expanded(child: Text(myName.toString(), textAlign: TextAlign.center, maxLines: 2,
                overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10))),
            ])),
            const Padding(padding:EdgeInsets.symmetric(horizontal:5),child:Text('VS', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900))),
            Expanded(child: Row(children: [
              SizedBox(width: 78, child: _clanBannerVisual(
                clanId: opponentClanId, name: opponentName, tag: opponentTag, height: 48)),
              const SizedBox(width: 6),
              Expanded(child: Text(opponentName.toString(), textAlign: TextAlign.center, maxLines: 2,
                overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10))),
            ])),
          ]),
          const SizedBox(height: 8),
          Text('ترکیب‌ها: ${_fa(myCount)} در برابر ${_fa(opponentCount)}  •  کد اتاق: ${match['room_code']}',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          if (status == 'completed')
            Padding(padding: const EdgeInsets.only(top: 7), child: Text(
              '${_fa(myScore)} : ${_fa(opponentScore)}',
              style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: 18))),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: status == 'waiting'
                ? (joined ? () => context.push('/match/$matchId') : () => _joinTeamMatch(matchId))
                : (joined ? () => context.push('/match/$matchId') : null),
            icon: Icon(joined ? Icons.login_rounded : Icons.group_add_rounded),
            label: Text(status == 'waiting'
                ? (joined ? 'ورود به لابی مسابقه' : 'پیوستن به ترکیب کلن')
                : (joined ? 'مشاهده مسابقه' : 'ثبت‌نام بسته شده')),
          )),
        ]),
      ),
    );
  }

  Widget _discoverCard(Map<String, dynamic> c) {
    final joined = c['requested'] == true;
    final inClan = _myClan != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: double.infinity, child: _clanBannerVisual(
            clanId: c['id'], name: c['name'], tag: c['tag'], height: 82)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 3),
              Text('${_fa(c['member_count'])} / ${_fa(c['member_limit'])} عضو  •  ${_fa(c['week_points'])} امتیاز هفتگی',
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
            ])),
            if (c['is_open'] == true && !inClan) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: joined ? null : () => _act('join-${c['id']}', () async {
                  await _db.rpc('request_clan_join', params: {'p_clan_id': c['id']});
                }, success: 'درخواست عضویت ارسال شد.'),
                child: Text(joined ? 'در انتظار' : 'درخواست عضویت',
                  style: const TextStyle(fontSize: 10)),
              ),
            ],
          ]),
          const SizedBox(height: 8),
          _reputationBadge(c['id']),
          _honorBadges(c),
          if (c['is_open'] != true && !inClan)
            const Padding(padding: EdgeInsets.only(top: 7),
              child: Text('عضویت فقط با دعوت رهبر یا افسر کلن امکان‌پذیر است.',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 10))),
          if ((c['description'] ?? '').toString().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8),
              child: Text(c['description'].toString(),
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 11))),
          if (_canManage && c['id']?.toString() != _myClan?['id']?.toString())
            Align(alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => _challenge(c),
                icon: const Icon(Icons.sports_kabaddi_rounded, size: 17),
                label: const Text('دعوت به رقابت کلنی'),
              )),
        ]),
      ),
    );
  }

  Widget _leaderRow(int rank, Map<String, dynamic> c) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 76,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 25,
                  height: 25,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rank == 1
                        ? const Color(0xFFFFD166).withValues(alpha: .2)
                        : AppTheme.primary.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _fa(rank),
                    style: TextStyle(
                      color: rank == 1
                          ? const Color(0xFFFFD166)
                          : AppTheme.accent,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 70,
                  height: 34,
                  child: _clanBannerVisual(
                    clanId: c['clan_id'],
                    name: c['name'],
                    tag: c['tag'],
                    height: 34,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _publicClanEmblem(c['clan_id'], c['tag'], size: 28),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${c['name']}  [${c['tag']}]',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (_publicClanLooks[c['clan_id']?.toString()]?['entrance_key'] != null)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 3),
                        child: Icon(Icons.auto_awesome_rounded,
                            color: Color(0xFFFFD166), size: 14),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '${_fa(c['members'])} عضو  •  ${_fa(c['wins'])} برد از ${_fa(c['matches'])} مسابقه',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 9,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                _reputationBadge(c['clan_id'], compact: true),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fa(c['points']),
                style: const TextStyle(
                  color: Color(0xFFFFD166),
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const Text(
                'امتیاز هفتگی',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 8),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _hero(String title,String subtitle,IconData icon)=>Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(borderRadius:BorderRadius.circular(21),gradient:const LinearGradient(colors:[Color(0xFF49366F),Color(0xFF22243D)])),child:Row(children:[Icon(icon,color:const Color(0xFFFFD166),size:34),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),const SizedBox(height:5),Text(subtitle,style:const TextStyle(color:AppTheme.textMuted,fontSize:11,height:1.5))]))]));
  Widget _metric(String label,String value,IconData icon)=>Container(padding:const EdgeInsets.symmetric(vertical:12,horizontal:8),decoration:BoxDecoration(color:AppTheme.surface,borderRadius:BorderRadius.circular(15),border:Border.all(color:AppTheme.primary.withValues(alpha:.25))),child:Column(children:[Icon(icon,color:AppTheme.accent,size:19),const SizedBox(height:5),Text(value,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),Text(label,textAlign:TextAlign.center,style:const TextStyle(color:AppTheme.textMuted,fontSize:9))]));
  Widget _sectionTitle(String title,String trailing)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(children:[Text(title,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),const Spacer(),Text(trailing,style:const TextStyle(color:AppTheme.accent,fontSize:11))]));
  Widget _actionCard(String title,String subtitle,IconData icon,VoidCallback action)=>Card(child:ListTile(onTap:action,leading:Icon(icon,color:AppTheme.accent,size:27),title:Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text(subtitle,style:const TextStyle(color:AppTheme.textMuted,fontSize:11)),trailing:const Icon(Icons.chevron_left_rounded)));
  String _role(Object? role)=>switch(role){'leader'=>'رهبر کلن','officer'=>'افسر','member'=>'عضو',_=>'بازیکن'};

  Future<void> _leaveClan() async {
    if (_myClan?['role']=='leader' && _rows(_hub['members']).length>1) {
      _toast('ابتدا رهبری را به یکی از اعضا منتقل کن.');
      return;
    }
    await _act('leave',()async{await _db.rpc('leave_clan');},success:'از کلن خارج شدی.');
  }

  Future<void> _transferLeadership() async {
    final members=_rows(_hub['members']).where((m)=>m['role']!='leader').toList();
    if(members.isEmpty){_toast('عضو دیگری برای انتقال رهبری وجود ندارد.');return;}
    String? selected=members.first['user_id']?.toString();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:const Text('انتقال رهبری'),
      content:DropdownButtonFormField<String>(value:selected,items:members.map((m)=>DropdownMenuItem(value:m['user_id'].toString(),child:Text((m['display_name']??m['username']).toString()))).toList(),onChanged:(v)=>setDialog(()=>selected=v)),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('انتقال'))],
    )));
    if(ok==true&&selected!=null){await _act('transfer',()async{await _db.rpc('transfer_clan_leadership',params:{'p_user_id':selected});},success:'رهبری کلن منتقل شد.');}
  }
}

class _EmptyHint extends StatelessWidget {
 const _EmptyHint(this.text);
 final String text;
 @override Widget build(BuildContext context)=>Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:AppTheme.surface,borderRadius:BorderRadius.circular(16)),child:Text(text,textAlign:TextAlign.center,style:const TextStyle(color:AppTheme.textMuted,fontSize:11)));
}
