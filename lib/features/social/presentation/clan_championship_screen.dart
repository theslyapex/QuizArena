// ignore_for_file: require_trailing_commas, prefer_interpolation_to_compose_strings, deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class ClanChampionshipScreen extends StatefulWidget {
  const ClanChampionshipScreen({super.key});
  @override
  State<ClanChampionshipScreen> createState() => _ClanChampionshipScreenState();
}

class _ClanChampionshipScreenState extends State<ClanChampionshipScreen> {
  final db = Supabase.instance.client;
  Map<String, dynamic> data = {};
  bool loading = true;
  bool joining = false;
  final Set<String> busy = {};

  List<Map<String, dynamic>> rows(Object? value) => value is List
      ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : [];

  String fa(Object? value) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i = en.indexOf(c);
      return i < 0 ? c : fa[i];
    }).join();
  }

  Map<String, dynamic> get cup => data['championship'] is Map
      ? Map<String, dynamic>.from(data['championship']) : {};

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    try {
      final value = await db.rpc('get_clan_championship');
      if (mounted) setState(() => data = value is Map ? Map<String, dynamic>.from(value) : {});
    } catch (_) {
      toast('اطلاعات جام قهرمانی دریافت نشد.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void toast(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> join() async {
    if (joining) return;
    setState(() => joining = true);
    try {
      final result = await db.rpc('join_clan_championship');
      toast(result is Map && result['started'] == true
          ? 'ظرفیت تکمیل شد؛ قرعه‌کشی جام انجام شد!'
          : 'کلن با موفقیت در جام ثبت‌نام شد.');
      await load();
    } catch (e) {
      final raw = e.toString().toLowerCase();
      toast(raw.contains('at least two')
          ? 'برای ثبت‌نام، کلن باید حداقل ۲ عضو فعال داشته باشد.'
          : raw.contains('leader or officer')
              ? 'فقط رهبر یا افسر کلن می‌تواند ثبت‌نام کند.'
              : 'ثبت‌نام انجام نشد. وضعیت کلن و جام را بررسی کن.');
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  Future<void> openMatch(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      final result = await db.rpc('create_clan_championship_match', params: {'p_bracket_match_id': id});
      final matchId = result is Map ? result['match_id']?.toString() : null;
      if (matchId != null && mounted) context.push('/match/' + matchId);
      await load();
    } catch (_) {
      toast('ساخت اتاق ممکن نشد. فقط رهبر یا افسر کلن‌های حاضر می‌تواند اتاق بسازد.');
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  Future<void> joinMatch(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      final result = await db.rpc('join_clan_championship_match', params: {'p_bracket_match_id': id});
      final matchId = result is Map ? result['match_id']?.toString() : null;
      if (matchId != null && mounted) context.push('/match/' + matchId);
    } catch (_) {
      toast('پیوستن به مسابقه انجام نشد. احتمالاً لابی بسته شده یا در مسابقه دیگری هستی.');
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    final entries = rows(data['entries']);
    final bracket = rows(data['bracket']);
    final status = cup['status']?.toString() ?? 'registration';
    final myClanId = cup['my_clan_id']?.toString();
    final joined = cup['joined'] == true;
    final myRole = data['my_role']?.toString();
    final manager = myRole == 'leader' || myRole == 'officer';
    return Scaffold(
      appBar: AppBar(title: const Text('جام قهرمانی کلن‌ها'),
        actions: [
          IconButton(tooltip: 'تالار افتخارات', onPressed: () => context.push('/clan-hall-of-fame'), icon: const Icon(Icons.military_tech_rounded)),
          IconButton(onPressed: loading ? null : load, icon: const Icon(Icons.refresh_rounded)),
        ]),
      body: loading && data.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: load, child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                hero(status),
                const SizedBox(height: 14),
                prizes(),
                const SizedBox(height: 18),
                section('کلن‌های ثبت‌نام‌شده', fa(entries.length) + ' / ' + fa(cup['capacity'] ?? 8)),
                if (entries.isEmpty) empty('هنوز کلنی ثبت‌نام نکرده است. اولین کلن باشید که وارد جام می‌شود.')
                else ...entries.map(entryTile),
                if (status == 'registration') ...[
                  const SizedBox(height: 12),
                  if (myClanId == null)
                    empty('برای حضور در جام ابتدا باید عضو یک کلن شوی.')
                  else if (joined)
                    statusPill('کلن شما در این جام ثبت‌نام شده است.', Icons.verified_rounded)
                  else
                    SizedBox(height: 50, child: FilledButton.icon(
                      onPressed: joining ? null : join,
                      icon: joining ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.shield_rounded),
                      label: const Text('ثبت‌نام کلن در جام'))),
                ],
                if (status == 'in_progress' || status == 'completed') ...[
                  const SizedBox(height: 22),
                  section('جدول حذفی مسابقات', status == 'completed' ? 'پایان‌یافته' : 'در جریان'),
                  for (var round = 1; round <= 3; round++)
                    if (bracket.any((m) => (m['round_number'] as num?)?.toInt() == round)) ...[
                      Padding(padding: const EdgeInsets.only(top: 12, bottom: 8),
                        child: Text(round == 1 ? 'یک‌چهارم نهایی' : round == 2 ? 'نیمه‌نهایی' : 'فینال',
                          style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900))),
                      ...bracket.where((m) => (m['round_number'] as num?)?.toInt() == round)
                          .map((m) => matchTile(m, manager)),
                    ],
                  if (status == 'completed')
                    statusPill(cup['champion_clan_id'] == myClanId
                        ? 'تبریک! کلن شما قهرمان این دوره شد.'
                        : 'قهرمان این دوره: ' + championName(bracket, cup['champion_clan_id']?.toString()), Icons.emoji_events_rounded),
                ],
              ],
            )),
    );
  }

  String championName(List<Map<String, dynamic>> bracket, String? championId) {
    for (final item in bracket) {
      if ((item['round_number'] as num?)?.toInt() != 3) continue;
      if (item['clan_a_id']?.toString() == championId) return item['clan_a_name'].toString() + ' [' + item['clan_a_tag'].toString() + ']';
      if (item['clan_b_id']?.toString() == championId) return item['clan_b_name'].toString() + ' [' + item['clan_b_tag'].toString() + ']';
    }
    return 'در حال ثبت';
  }

  Widget hero(String status) => Container(
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xFF624A9D), Color(0xFF292540), Color(0xFF171D30)]),
      border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .38)),
      boxShadow: [BoxShadow(color: const Color(0xFF8061C9).withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 9))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166), size: 38),
        SizedBox(width: 10), Expanded(child: Text('راه قهرمانی از اتحاد می‌گذرد',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)))]),
      const SizedBox(height: 10),
      Text(cup['description']?.toString() ?? 'هشت کلن، سه مرحله حذفی و یک قهرمان.',
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7)),
      const SizedBox(height: 13),
      Wrap(spacing: 7, runSpacing: 7, children: [
        chip('۸ کلن', Icons.groups_rounded), chip('۳ مرحله', Icons.account_tree_rounded),
        chip(status == 'registration' ? 'ثبت‌نام آزاد' : status == 'in_progress' ? 'در حال رقابت' : 'پایان‌یافته', Icons.bolt_rounded),
      ]),
    ]),
  );

  Widget prizes() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .25))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('جوایز اختصاصی اعضای کلن', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFD166))),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: prize('قهرمان', '۵۰۰ سکه + ۱ الماس', Icons.workspace_premium_rounded, const Color(0xFFFFD166))),
        const SizedBox(width: 8),
        Expanded(child: prize('نایب‌قهرمان', '۲۰۰ سکه', Icons.military_tech_rounded, AppTheme.accent)),
      ]),
      const SizedBox(height: 8),
      const Text('پاداش به هر عضو فعال کلن قهرمان و نایب‌قهرمان تعلق می‌گیرد.',
        style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
    ]),
  );

  Widget entryTile(Map<String, dynamic> e) => Container(
    margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .035), borderRadius: BorderRadius.circular(13)),
    child: Row(children: [
      Container(width: 34, height: 34, alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFFFFD166).withValues(alpha: .12), borderRadius: BorderRadius.circular(11)),
        child: Text(fa(e['seed']), style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900))),
      const SizedBox(width: 10),
      Expanded(child: Text(e['clan_name'].toString() + ' [' + e['clan_tag'].toString() + ']',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
      if (e['is_my_clan'] == true) const Icon(Icons.verified_rounded, color: AppTheme.accent, size: 18),
    ]),
  );

  Widget matchTile(Map<String, dynamic> m, bool manager) {
    final status = m['status']?.toString() ?? 'ready';
    final mine = m['my_match'] == true;
    final matchId = m['match_id']?.toString();
    final done = status == 'completed';
    final a = m['clan_a_id']?.toString(), b = m['clan_b_id']?.toString();
    final winner = m['winner_clan_id']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .035), borderRadius: BorderRadius.circular(16),
        border: Border.all(color: winner != null ? const Color(0xFFFFD166).withValues(alpha: .35) : Colors.white.withValues(alpha: .06))),
      child: Column(children: [
        Row(children: [
          clanName(m['clan_a_name'], m['clan_a_tag'], winner == a),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('VS', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 10))),
          clanName(m['clan_b_name'], m['clan_b_tag'], winner == b),
        ]),
        const SizedBox(height: 10),
        Text(done ? 'مسابقه به پایان رسیده' : status == 'ready' ? 'آماده شروع' : 'اتاق مسابقه باز است',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        if (mine && !done) ...[
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: matchId != null
                ? (m['my_joined'] == true ? () => context.push('/match/' + matchId) : status == 'waiting' ? () => joinMatch(m) : null)
                : status == 'ready' && manager ? () => openMatch(m) : null,
            icon: Icon(matchId != null ? (m['my_joined'] == true ? Icons.login_rounded : Icons.group_add_rounded) : Icons.sports_esports_rounded),
            label: Text(matchId != null ? (m['my_joined'] == true ? 'ورود به لابی مسابقه' : status == 'waiting' ? 'پیوستن به ترکیب کلن' : 'مسابقه در حال برگزاری') : 'ساخت اتاق مسابقه'))),
        ],
      ]),
    );
  }

  Widget clanName(Object? name, Object? tag, bool winner) => Expanded(child: Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(color: winner ? const Color(0x22FFD166) : Colors.white.withValues(alpha: .045),
      borderRadius: BorderRadius.circular(11)),
    child: Column(children: [
      Text(name?.toString() ?? 'کلن', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: winner ? const Color(0xFFFFD166) : null)),
      Text('[' + (tag?.toString() ?? '') + ']', style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
    ]),
  ));

  Widget section(String title, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
      const Spacer(), Text(value, style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 11))]),
  );

  Widget chip(String label, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: const Color(0xFFFFD166)), const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget prize(String title, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(13)),
    child: Column(children: [
      Icon(icon, color: color, size: 25), const SizedBox(height: 5),
      Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 11)),
      const SizedBox(height: 4), Text(value, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
    ]),
  );

  Widget empty(String message) => Container(
    padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(15)),
    child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.6)),
  );

  Widget statusPill(String message, IconData icon) => Container(
    margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: .18), borderRadius: BorderRadius.circular(14)),
    child: Row(children: [Icon(icon, color: const Color(0xFFFFD166)), const SizedBox(width: 9),
      Expanded(child: Text(message, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)))]),
  );
}
