import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';

class SeasonChampionsScreen extends StatefulWidget {
  const SeasonChampionsScreen({super.key});

  @override
  State<SeasonChampionsScreen> createState() => _SeasonChampionsScreenState();
}

class _SeasonChampionsScreenState extends State<SeasonChampionsScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _seasons = [];
  final Map<String, String?> _frames = {};
  final Map<String, bool> _shams = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _digits(Object? value) {
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((c) {
      final i = latin.indexOf(c);
      return i < 0 ? c : persian[i];
    }).join();
  }

  String _date(Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (date == null) return 'نامشخص';
    return '${_digits(date.year)}/${_digits(date.month.toString().padLeft(2, '0'))}/${_digits(date.day.toString().padLeft(2, '0'))}';
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _db.rpc('get_season_champions');
      final seasons = (result as List).whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e)).toList();
      final ids = <String>{};
      for (final season in seasons) {
        final podium = season['podium'];
        if (podium is List) {
          for (final player in podium.whereType<Map>()) {
            final id = player['user_id']?.toString();
            if (id != null && id.isNotEmpty) ids.add(id);
          }
        }
      }
      final frames = await Future.wait(ids.map((id) async {
        try {
          final result = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, (result as Map)['profile_frame_key']?.toString());
        } catch (_) {
          return MapEntry<String, String?>(id, null);
        }
      }));

      final shams = await Future.wait(ids.map((id) async {
        try { final result = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id}); return MapEntry(id, (result as Map)['shams_badge_key']?.toString() == 'badge_shams'); }
        catch (_) { return MapEntry<String, bool>(id, false); }
      }));
      if (!mounted) return;
      setState(() {
        _seasons = seasons;
        _frames..clear()..addEntries(frames);
        _shams..clear()..addEntries(shams);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'دریافت آرشیو قهرمانان ممکن نشد.'; _loading = false; });
    }
  }

  Widget _podiumPlayer(Map<String, dynamic> player) {
    final rank = (player['rank'] as num?)?.toInt() ?? 0;
    final id = player['user_id']?.toString() ?? '';
    final name = player['display_name']?.toString().trim().isNotEmpty == true
        ? player['display_name'].toString() : player['username']?.toString() ?? 'بازیکن';
    final path = player['avatar_path']?.toString();
    final avatarUrl = path == null || path.isEmpty ? null : _db.storage.from('avatars').getPublicUrl(path);
    final color = switch (rank) {
      1 => const Color(0xFFFFD166),
      2 => const Color(0xFFBEC9D8),
      3 => const Color(0xFFCD8A58),
      _ => AppTheme.accent,
    };
    final icon = switch (rank) {
      1 => Icons.emoji_events_rounded,
      2 => Icons.workspace_premium_rounded,
      3 => Icons.military_tech_rounded,
      _ => Icons.stars_rounded,
    };
    return InkWell(
      onTap: id.isEmpty ? null : () => context.push('/player/$id'),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.only(top: 9),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: .27)),
        ),
        child: Row(children: [
          Container(width: 34, height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: .15), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 10),
          PremiumProfileFrame(
            frameKey: _frames[id], size: 42,
            child: CircleAvatar(
              radius: 21,
              backgroundColor: AppTheme.primary.withValues(alpha: .2),
              backgroundImage: avatarUrl == null ? null : NetworkImage(avatarUrl),
              child: avatarUrl == null ? const Icon(Icons.person_rounded) : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShamsName(name:name,equipped:_shams[id] == true, maxLines:1, overflow:TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
            const SizedBox(height: 3),
            Text(player['honor_title']?.toString() ?? 'بازیکن برتر',
              style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${_digits(player['points'])} امتیاز',
              style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 13)),
            Text('${_digits(player['wins'])} برد',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          ]),
        ]),
      ),
    );
  }

  Widget _seasonCard(Map<String, dynamic> season) {
    final podium = season['podium'] is List ? List<dynamic>.from(season['podium']) : <dynamic>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(0xFF40346F), Color(0xFF24233F), Color(0xFF191E31)]),
        border: Border.all(color: AppTheme.accent.withValues(alpha: .23)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42,
            decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.emoji_events_rounded, color: AppTheme.accent, size: 24)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(season['title_fa']?.toString() ?? 'فصل رقابتی',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text('فصل ${_digits(season['season_number'])} · ${_digits(season['participant_count'])} شرکت‌کننده',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          ])),
          const Icon(Icons.verified_rounded, color: Color(0xFF55C995)),
        ]),
        const SizedBox(height: 12),
        Text('${_date(season['starts_at'])} تا ${_date(season['ends_at'])}',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        if (podium.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 16),
            child: Text('برای این فصل سکوی قهرمانی ثبت نشده است.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 12)))
        else
          for (final raw in podium)
            if (raw is Map) _podiumPlayer(Map<String, dynamic>.from(raw)),
        if (podium.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
            child: const Row(children: [
              Icon(Icons.card_giftcard_rounded, color: AppTheme.accent, size: 17),
              SizedBox(width: 8),
              Expanded(child: Text('پاداش سکو: ۱۰۰۰، ۵۰۰ و ۲۵۰ سکه برای سه رتبه نخست',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 10))),
            ]),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تالار قهرمانان فصل‌ها'),
        actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))]),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!), TextButton(onPressed: _load, child: const Text('تلاش دوباره')),
          ]))
        : RefreshIndicator(
          onRefresh: _load,
          child: _seasons.isEmpty
            ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(24),
                children: const [
                  SizedBox(height: 70),
                  Icon(Icons.emoji_events_outlined, size: 72, color: AppTheme.accent),
                  SizedBox(height: 18),
                  Center(child: Text('هنوز فصلی به پایان نرسیده است',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                  SizedBox(height: 8),
                  Center(child: Text('با پایان فصل اول، قهرمانان و مدال‌آوران اینجا ثبت می‌شوند.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppTheme.textMuted, height: 1.7))),
                ])
            : ListView(physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16), children: [
                  Container(
                    padding: const EdgeInsets.all(17),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(colors: [Color(0xFF5A459F), Color(0xFF282746)]),
                    ),
                    child: const Row(children: [
                      Icon(Icons.military_tech_rounded, color: Color(0xFFFFD166), size: 34),
                      SizedBox(width: 12),
                      Expanded(child: Text('نام‌هایی که در تاریخ آرنا ماندگار شدند',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, height: 1.5))),
                    ]),
                  ),
                  for (final season in _seasons) _seasonCard(season),
                ]),
        ),
    );
  }
}
