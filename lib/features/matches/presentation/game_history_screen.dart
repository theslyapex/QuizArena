import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';

class GameHistoryScreen extends StatefulWidget {
  const GameHistoryScreen({super.key});

  @override
  State<GameHistoryScreen> createState() => _GameHistoryScreenState();
}

class _GameHistoryScreenState extends State<GameHistoryScreen> {
  final _client = Supabase.instance.client;
  final Map<String, Map<String, dynamic>> _looks = {};
  List<Map<String, dynamic>> _history = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  String _filter = 'all';
  Map<String, dynamic> _selfProfile = {};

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
    if (raw == null) return 'زمان نامشخص';
    final date = DateTime.tryParse(raw.toString())?.toLocal();
    if (date == null) return 'زمان نامشخص';
    return '${_digits(date.year)}/${_digits(date.month.toString().padLeft(2, '0'))}/${_digits(date.day.toString().padLeft(2, '0'))}  •  ${_digits(date.hour.toString().padLeft(2, '0'))}:${_digits(date.minute.toString().padLeft(2, '0'))}';
  }

  Future<void> _load({bool append = false}) async {
    if (append && (_loadingMore || !_hasMore)) return;
    setState(() {
      if (append) { _loadingMore = true; } else { _loading = true; _error = null; }
    });
    try {
      final raw = await _client.rpc('get_my_game_history', params: {
        'p_limit': 50,
        'p_offset': append ? _history.length : 0,
      });
      Map<String, dynamic>? ownProfileRaw;
      try {
        ownProfileRaw = await _client.from('profiles')
            .select('display_name,avatar_path')
            .eq('user_id', _client.auth.currentUser!.id)
            .maybeSingle();
      } catch (_) {
        ownProfileRaw = null;
      }
      final rows = (raw as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      final ids = <String>{};
      for (final item in rows) {
        final players = item['players'] ?? item['participants'];
        if (players is List) {
          for (final player in players.whereType<Map>()) {
            final id = player['user_id']?.toString();
            if (id != null && id.isNotEmpty) ids.add(id);
          }
        }
        final opponentId = item['opponent_user_id']?.toString();
        if (opponentId != null && opponentId.isNotEmpty) ids.add(opponentId);
      }
      final missing = ids.where((id) => !_looks.containsKey(id)).toList();
      final loadedLooks = await Future.wait(missing.map((id) async {
        try {
          final result = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
          return MapEntry(id, result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{});
        } catch (_) {
          return MapEntry(id, <String, dynamic>{});
        }
      }));
      if (!mounted) return;
      _looks.addEntries(loadedLooks);
      setState(() {
        _history = append ? [..._history, ...rows] : rows;
        _hasMore = rows.length == 50;
        _selfProfile = ownProfileRaw ?? _selfProfile;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!append) _error = 'دریافت تاریخچه بازی‌ها انجام نشد. اتصال را بررسی و دوباره تلاش کن.';
      });
      if (append) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('دریافت بازی‌های بیشتر انجام نشد. دوباره تلاش کن.')),
        );
      }
    }
  }

  List<Map<String, dynamic>> get _visible => _history.where((item) {
    switch (_filter) {
      case 'duel': return item['type'] == 'duel';
      case 'battle': return item['type'] == 'battle';
      case 'async': return item['type'] == 'async';
      case 'clan': return item['type'] == 'clan_async' || (item['type'] == 'battle' && item['winner_clan_id'] != null);
      case 'practice': return item['type'] == 'practice';
      default: return true;
    }
  }).toList();

  String _typeLabel(Map<String, dynamic> item) => switch (item['type']) {
    'duel' => 'دوئل یک‌به‌یک',
    'battle' => item['winner_clan_id'] != null ? 'نبرد تیمی کلن‌ها' : 'نبرد گروهی',
    'async' => 'چالش غیرهم‌زمان',
    'clan_async' => 'چالش غیرهم‌زمان کلن',
    'practice' => 'تمرین آزاد',
    _ => 'مسابقه',
  };

  IconData _typeIcon(Map<String, dynamic> item) => switch (item['type']) {
    'duel' => Icons.sports_martial_arts_rounded,
    'battle' => Icons.groups_rounded,
    'async' || 'clan_async' => Icons.hourglass_bottom_rounded,
    'practice' => Icons.menu_book_rounded,
    _ => Icons.sports_esports_rounded,
  };

  bool _isFinalClanAsync(Map<String, dynamic> item) {
    if (item['status'] == 'expired') return true;
    final raw = item['participants'];
    if (raw is! List || raw.isEmpty) return false;
    return raw.whereType<Map>().every((player) => player['status'] == 'completed');
  }

  bool? _won(Map<String, dynamic> item) {
    if (item['type'] == 'practice') return null;
    if (item['type'] == 'async') return item['is_winner'] as bool?;
    if (item['type'] == 'clan_async') {
      if (!_isFinalClanAsync(item)) return null;
      final winner = item['winner_user_id']?.toString();
      if (winner == null) return null;
      return winner == _client.auth.currentUser?.id;
    }
    if (item['type'] == 'battle' && item['winner_clan_id'] != null) {
      return null;
    }
    final winner = item['winner_user_id']?.toString();
    if (winner == null) return null;
    return winner == _client.auth.currentUser?.id;
  }

  String _outcome(Map<String, dynamic> item) {
    if (item['type'] == 'practice') return 'تمرین ثبت‌شده';
    if (item['type'] == 'battle' && item['winner_clan_id'] != null) {
      final a = item['clan_a_score'] ?? 0;
      final b = item['clan_b_score'] ?? 0;
      if (a == b) return 'تساوی کلن‌ها';
      final myClan = item['clan_a_name']?.toString() ?? '';
      final otherClan = item['clan_b_name']?.toString() ?? '';
      final won = item['winner_clan_id']?.toString();
      return 'برنده: ${a >= b ? myClan : otherClan}';
    }
    final won = _won(item);
    if (won == true) return 'پیروزی';
    if (won == false) return 'شکست';
    return 'نتیجه نامشخص';
  }

  String _avatarUrl(Object? raw) {
    final path = raw?.toString() ?? '';
    if (path.isEmpty) return '';
    return path.startsWith('http') ? path : _client.storage.from('avatars').getPublicUrl(path);
  }

  Widget _avatar(Map<String, dynamic> player, {double size = 43}) {
    final id = player['user_id']?.toString() ?? '';
    final look = _looks[id] ?? const <String, dynamic>{};
    final frame = look['profile_frame_key']?.toString();
    final url = _avatarUrl(player['avatar_path']);
    final photo = url.isEmpty
        ? Container(
            color: AppTheme.primary.withValues(alpha: .2),
            alignment: Alignment.center,
            child: Text(
              (player['display_name']?.toString().trim().isNotEmpty ?? false)
                  ? player['display_name'].toString().trim().substring(0, 1)
                  : '؟',
              style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white),
            ),
          )
        : Image.network(url, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: AppTheme.primary.withValues(alpha: .2),
              alignment: Alignment.center,
              child: const Icon(Icons.person_rounded, color: Colors.white70),
            ));
    return PremiumProfileFrame(
      frameKey: frame,
      size: size,
      child: ClipOval(child: SizedBox(width: size * .78, height: size * .78, child: photo)),
    );
  }

  List<Map<String, dynamic>> _participants(Map<String, dynamic> item) {
    final raw = item['players'] ?? item['participants'];
    if (raw is List) {
      return raw.whereType<Map>().map((p) => Map<String, dynamic>.from(p)).toList();
    }
    if (item['type'] == 'async' && item['opponent_user_id'] != null) {
      return [
        {'user_id': item['opponent_user_id'], 'display_name': item['opponent_name'], 'avatar_path': item['opponent_avatar_path'], 'score': item['opponent_score']},
        {'user_id': _client.auth.currentUser?.id,
          'display_name': _selfProfile['display_name']?.toString() ?? 'شما',
          'avatar_path': _selfProfile['avatar_path'], 'score': item['my_score']},
      ];
    }
    return [];
  }

  void _showDetails(Map<String, dynamic> item) {
    final players = _participants(item);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF171D32),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
          child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(9)))),
              const SizedBox(height: 18),
              Text(_typeLabel(item), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text(_date(item['finished_at'] ?? item['created_at']), style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _detailPill('تعداد سؤال', _digits(item['question_count'] ?? 0), Icons.quiz_rounded),
                if (item['my_score'] != null) _detailPill('امتیاز شما', _digits(item['my_score']), Icons.stars_rounded),
                if (item['my_correct_answers'] != null) _detailPill('پاسخ صحیح', _digits(item['my_correct_answers']), Icons.check_circle_rounded),
                if (item['earned_coins'] != null) _detailPill('سکه دریافتی', _digits(item['earned_coins']), Icons.monetization_on_rounded),
              ]),
              if (item['category_title'] != null) ...[
                const SizedBox(height: 14),
                Text('دسته‌بندی: ${item['category_title']}', style: const TextStyle(color: AppTheme.textMuted)),
              ],
              if (players.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text('بازیکنان این رقابت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                const SizedBox(height: 9),
                for (final player in players) _playerRow(player, item),
              ],
              if (item['type'] == 'battle' && item['winner_clan_id'] != null) ...[
                const SizedBox(height: 12),
                Text('${item['clan_a_name']}  ${_digits(item['clan_a_score'] ?? 0)}  -  ${_digits(item['clan_b_score'] ?? 0)}  ${item['clan_b_name']}',
                  textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900)),
              ],
              const SizedBox(height: 18),
              OutlinedButton.icon(onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded), label: const Text('بستن')),
            ],
          )),
        ),
      ),
    );
  }

  Widget _detailPill(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .055), borderRadius: BorderRadius.circular(13)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: AppTheme.accent),
      const SizedBox(width: 6),
      Text('$label: $value', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
    ]),
  );

  Widget _playerRow(Map<String, dynamic> player, Map<String, dynamic> item) {
    final id = player['user_id']?.toString();
    final isMe = id == _client.auth.currentUser?.id;
    final winner = id != null && id == item['winner_user_id']?.toString() &&
        (item['type'] != 'clan_async' || _isFinalClanAsync(item)) &&
        (item['type'] != 'async' || item['is_winner'] != null);
    final name = player['display_name']?.toString() ?? 'بازیکن';
    final shams = _looks[id]?['shams_badge_key']?.toString() == 'badge_shams';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        _avatar(player, size: 43),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ShamsName(name: isMe ? '$name (شما)' : name, equipped: shams,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(winner ? 'برنده مسابقه' : (player['status'] == 'completed' ? 'پایان‌یافته' : 'شرکت‌کننده'),
            style: TextStyle(fontSize: 9, color: winner ? AppTheme.accent : AppTheme.textMuted)),
        ])),
        Text(_digits(player['score'] ?? 0), style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 15)),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? '';
    final won = _won(item);
    final color = type == 'practice' ? const Color(0xFF63C9F2)
        : type == 'duel' ? const Color(0xFFFFC857)
        : type == 'battle' ? const Color(0xFF9B86FF)
        : const Color(0xFF42D6A4);
    final players = _participants(item);
    final headline = type == 'practice'
        ? (item['category_title']?.toString() ?? 'همه دسته‌ها')
        : type == 'async'
            ? 'مقابل ${item['opponent_name'] ?? 'بازیکن'}'
            : type == 'clan_async'
                ? (item['clan_name']?.toString() ?? 'رقابت کلن')
                : '${_digits(players.length)} بازیکن در رقابت';
    final outcome = _outcome(item);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showDetails(item),
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
              colors: [color.withValues(alpha: .16), const Color(0xFF1D2540), const Color(0xFF171D32)]),
            border: Border.all(color: color.withValues(alpha: .34)),
            boxShadow: [BoxShadow(color: color.withValues(alpha: .06), blurRadius: 18, offset: const Offset(0, 6))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(
                color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(13)),
                child: Icon(_typeIcon(item), color: color, size: 22)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_typeLabel(item), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(_date(item['finished_at'] ?? item['created_at']),
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
              ])),
              if (won == true) _statusChip('پیروزی', const Color(0xFF35D49A))
              else if (won == false) _statusChip('شکست', const Color(0xFFFF7777))
              else if (type == 'practice') _statusChip('تمرین', color)
              else _statusChip('ثبت‌شده', const Color(0xFFFFD166)),
            ]),
            const SizedBox(height: 13),
            Text(headline, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            const SizedBox(height: 11),
            if (players.isNotEmpty) ...[
              Row(children: [
                for (final player in players.take(4)) Padding(
                  padding: const EdgeInsetsDirectional.only(end: 7),
                  child: _avatar(player, size: 37),
                ),
                const Spacer(),
                Text(_digits(item['my_score'] ?? item['my_correct_answers'] ?? 0),
                  style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w900)),
                const SizedBox(width: 4),
                Text(type == 'practice' ? 'پاسخ صحیح' : 'امتیاز شما',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 9)),
              ]),
              const SizedBox(height: 7),
              Wrap(spacing: 10, runSpacing: 4, children: [
                for (final player in players.take(4)) ShamsName(
                  name: player['display_name']?.toString() ?? 'بازیکن',
                  equipped: _looks[player['user_id']?.toString()]?['shams_badge_key']?.toString() == 'badge_shams',
                  style: const TextStyle(color: Color(0xFFD8D1EC), fontSize: 9, fontWeight: FontWeight.w700)),
              ]),
            ] else
              Row(children: [
                const Icon(Icons.quiz_outlined, size: 16, color: AppTheme.textMuted),
                const SizedBox(width: 6),
                Text('${_digits(item['question_count'] ?? 0)} سؤال',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                const Spacer(),
                Text(_digits(item['earned_coins'] ?? 0) + ' سکه',
                  style: const TextStyle(color: Color(0xFFFFD166), fontSize: 11, fontWeight: FontWeight.w900)),
              ]),
            if (type == 'battle' && item['winner_clan_id'] != null) ...[
              const SizedBox(height: 10),
              Text('${item['clan_a_name']}  ${_digits(item['clan_a_score'] ?? 0)} : ${_digits(item['clan_b_score'] ?? 0)}  ${item['clan_b_name']}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFFFFD166), fontSize: 10, fontWeight: FontWeight.w800)),
            ],
            const SizedBox(height: 9),
            Row(children: [
              Text(outcome, style: TextStyle(color: won == true ? const Color(0xFF35D49A) : won == false ? const Color(0xFFFF7777) : AppTheme.textMuted,
                fontSize: 10, fontWeight: FontWeight.w800)),
              const Spacer(),
              const Text('جزئیات مسابقه', style: TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w800)),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_left_rounded, color: AppTheme.accent, size: 16),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _statusChip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: .35))),
    child: Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w900)),
  );

  @override
  Widget build(BuildContext context) {
    final filters = [
      ('all', 'همه', Icons.grid_view_rounded),
      ('duel', 'یک‌به‌یک', Icons.sports_martial_arts_rounded),
      ('battle', 'گروهی', Icons.groups_rounded),
      ('async', 'غیرهم‌زمان', Icons.hourglass_bottom_rounded),
      ('clan', 'کلن', Icons.shield_rounded),
      ('practice', 'تمرین', Icons.menu_book_rounded),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('تاریخچه بازی'),
        actions: [IconButton(onPressed: _loading ? null : _load, tooltip: 'به‌روزرسانی', icon: const Icon(Icons.refresh_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                  colors: [Color(0xFF493477), Color(0xFF252748), Color(0xFF171D32)]),
                border: Border.all(color: const Color(0xFFB69CFF).withValues(alpha: .42)),
              ),
              child: Row(children: [
                Container(width: 54, height: 54, decoration: BoxDecoration(
                  shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFFFFD978), Color(0xFF9A72E8)]),
                  boxShadow: [BoxShadow(color: const Color(0xFFB69CFF).withValues(alpha: .25), blurRadius: 18)]),
                  child: const Icon(Icons.history_rounded, color: Color(0xFF201B39), size: 29)),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('آرشیو رقابت‌های تو', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text('تا اینجا ${_digits(_history.length)} مسابقه و جلسه بارگذاری شده',
                    style: const TextStyle(color: Color(0xFFD8D1EC), fontSize: 10)),
                ])),
                const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD978), size: 22),
              ]),
            ),
            const SizedBox(height: 16),
            SizedBox(height: 42, child: ListView(
              scrollDirection: Axis.horizontal,
              children: [for (final f in filters) Padding(
                padding: const EdgeInsetsDirectional.only(end: 7),
                child: ChoiceChip(
                  selected: _filter == f.$1,
                  onSelected: (_) => setState(() => _filter = f.$1),
                  avatar: Icon(f.$3, size: 15),
                  label: Text(f.$2),
                ),
              )],
            )),
            const SizedBox(height: 14),
            if (_loading && _history.isEmpty)
              const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              _emptyPanel(Icons.cloud_off_rounded, 'اتصال برقرار نشد', _error!, action: TextButton.icon(
                onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('تلاش دوباره')))
            else if (_visible.isEmpty)
              _emptyPanel(Icons.sports_esports_outlined, 'هنوز مسابقه‌ای اینجا نیست',
                'با انجام دوئل، نبرد گروهی، چالش غیرهم‌زمان یا تمرین آزاد، نتیجه‌ها در این بخش ثبت می‌شوند.')
            else
              for (final item in _visible) ...[
                _card(item),
                const SizedBox(height: 11),
              ],
            if (!_loading && _hasMore) ...[
              const SizedBox(height: 5),
              OutlinedButton.icon(
                onPressed: _loadingMore ? null : () => _load(append: true),
                icon: _loadingMore
                    ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.expand_more_rounded),
                label: Text(_loadingMore ? 'در حال دریافت...' : 'نمایش مسابقه‌های بیشتر'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _emptyPanel(IconData icon, String title, String subtitle, {Widget? action}) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .08))),
    child: Column(children: [
      Icon(icon, size: 39, color: AppTheme.accent),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
      const SizedBox(height: 6),
      Text(subtitle, textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
      if (action != null) ...[const SizedBox(height: 9), action],
    ]),
  );
}
