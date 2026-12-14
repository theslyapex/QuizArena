import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/cosmetic_showcase.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/shams_badge.dart';




class _MatchPlayerAvatar extends StatelessWidget {
  const _MatchPlayerAvatar({
    required this.name,
    required this.size,
    this.avatarPath,
  });

  final String name;
  final double size;
  final String? avatarPath;

  @override
  Widget build(BuildContext context) {
    final path = avatarPath?.trim() ?? '';
    final imageUrl = path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : Supabase.instance.client.storage.from('avatars').getPublicUrl(path);
    Widget fallback() => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Color(0xFF344A78), Color(0xFF245B58)]),
      ),
      child: Text(
        name.trim().isEmpty ? '؟' : name.trim().substring(0, 1),
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: size * .38, color: Colors.white),
      ),
    );

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: imageUrl == null
            ? fallback()
            : Image.network(
                imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback(),
              ),
      ),
    );
  }
}

class _LobbyStat extends StatelessWidget {
  const _LobbyStat({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .065),
      borderRadius: BorderRadius.circular(13)),
    child: Column(children: [
      Icon(icon, size: 17, color: const Color(0xFF7CE3C9)),
      const SizedBox(height: 5),
      Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontSize: 9, color: AppTheme.textMuted)),
    ]),
  ));
}

class _LobbyPlayerTile extends StatelessWidget {
  const _LobbyPlayerTile({
    super.key,
    required this.player,
    required this.isMe,
    required this.index,
    this.entranceEffectKey,
    this.shamsEquipped = false,
  });

  final Map<String, dynamic> player;
  final bool isMe;
  final int index;
  final String? entranceEffectKey;
  final bool shamsEquipped;

  @override
  Widget build(BuildContext context) {
    final ready = player['is_ready'] == true;
    final name = player['display_name']?.toString() ?? 'بازیکن';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: isMe
            ? const Color(0xFF245B58).withValues(alpha: .25)
            : AppTheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isMe
              ? const Color(0xFF39D6AE).withValues(alpha: .45)
              : const Color(0xFF35415F),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 39,
              height: 39,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [
                  AppTheme.primary.withValues(alpha: .75),
                  const Color(0xFF245B58),
                ]),
              ),
              child: _MatchPlayerAvatar(
                name: name,
                avatarPath: player['avatar_path']?.toString(),
                size: 39,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShamsName(
                    name: isMe ? '$name (شما)' : name,
                    equipped: shamsEquipped,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'بازیکن ${index + 1}',
                    style: const TextStyle(color: AppTheme.textMuted, fontSize: 9),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: (ready
                        ? const Color(0xFF39D6AE)
                        : const Color(0xFFFFC857))
                    .withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                  ready ? Icons.check_circle_rounded : Icons.hourglass_bottom_rounded,
                  size: 13,
                  color: ready
                      ? const Color(0xFF39D6AE)
                      : const Color(0xFFFFC857),
                ),
                const SizedBox(width: 4),
                Text(
                  ready ? 'آماده' : 'در انتظار',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: ready
                        ? const Color(0xFF39CFA6)
                        : const Color(0xFFFFD77D),
                  ),
                ),
              ]),
            ),
          ]),
          if (entranceEffectKey != null && entranceEffectKey!.isNotEmpty) ...[
            const SizedBox(height: 9),
            _PlayerEntranceEffect(effectKey: entranceEffectKey!),
          ],
        ],
      ),
    );
  }
}

class _PlayerEntranceEffect extends StatelessWidget {
  const _PlayerEntranceEffect({required this.effectKey});
  final String effectKey;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 150,
    child: CosmeticShowcase(
      itemKey: effectKey,
      slot: 'entrance_effect',
      height: 66,
    ),
  );
}

class _LobbyEmptySlot extends StatelessWidget {
  const _LobbyEmptySlot({required this.index});
  final int index;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .025),
      borderRadius: BorderRadius.circular(15), border: Border.all(
        color: const Color(0xFF46516B).withValues(alpha: .65), style: BorderStyle.solid)),
    child: Row(children: [
      Container(width: 39, height: 39, decoration: BoxDecoration(
        shape: BoxShape.circle, border: Border.all(color: const Color(0xFF46516B))),
        child: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF77839D), size: 18)),
      const SizedBox(width: 11),
      Expanded(child: Text('جایگاه ${index}، منتظر بازیکن',
        style: const TextStyle(color: Color(0xFF8995AE), fontSize: 11))),
      const Icon(Icons.more_horiz_rounded, color: Color(0xFF64718C)),
    ]),
  );
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
    child: Column(children: [
      Icon(icon, color: AppTheme.accent, size: 18),
      const SizedBox(height: 6),
      Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
      const SizedBox(height: 3),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 9, color: Color(0xFFD1CDEB))),
    ]),
  );
}

class _MatchRewardPanel extends StatelessWidget {
  const _MatchRewardPanel({
    required this.xp,
    required this.coins,
    required this.levelBefore,
    required this.levelAfter,
    required this.leveledUp,
    required this.formatNumber,
  });

  final int xp;
  final int coins;
  final int? levelBefore;
  final int? levelAfter;
  final bool leveledUp;
  final String Function(Object?) formatNumber;

  Widget _counter(int value, Color color, IconData icon, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: color.withValues(alpha: .24)),
        ),
        child: Column(children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: const Duration(milliseconds: 1250),
            curve: Curves.easeOutCubic,
            builder: (context, amount, child) => Text(
              formatNumber(amount.round()),
              style: TextStyle(color: color, fontSize: 21, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(color: Color(0xFFD1CDEB), fontSize: 10)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF263B59), Color(0xFF202442), Color(0xFF171E35)],
        ),
        border: Border.all(color: const Color(0xFF7CE3C9).withValues(alpha: .32)),
        boxShadow: [
          BoxShadow(color: const Color(0xFF43D7B3).withValues(alpha: .08), blurRadius: 20),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Row(children: [
          Icon(Icons.card_giftcard_rounded, color: Color(0xFF7CE3C9), size: 20),
          SizedBox(width: 8),
          Text('پاداش این مسابقه', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          Spacer(),
          Text('ثبت‌شده در حساب', style: TextStyle(color: Color(0xFF91A2BD), fontSize: 9)),
        ]),
        const SizedBox(height: 13),
        Row(children: [
          _counter(xp, const Color(0xFF9D8BFF), Icons.bolt_rounded, 'امتیاز تجربه'),
          if (coins > 0) ...[
            const SizedBox(width: 9),
            _counter(coins, const Color(0xFFFFC857), Icons.monetization_on_rounded, 'سکه ارتقای سطح'),
          ],
        ]),
        if (leveledUp && levelBefore != null && levelAfter != null) ...[
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF7956C8), Color(0xFFB17B36)]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: const Color(0xFF9D8BFF).withValues(alpha: .22), blurRadius: 14)],
            ),
            child: Row(children: [
              const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 23),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ارتقای سطح!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                Text(
                  'سطح ${formatNumber(levelBefore)}  ←  ${formatNumber(levelAfter)}',
                  style: const TextStyle(color: Color(0xFFF4EFFF), fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ])),
              const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFE6A6)),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _MatchAnswerOption extends StatelessWidget {
  const _MatchAnswerOption({required this.label, required this.text, required this.index,
    required this.enabled, required this.busy, required this.onTap});
  final String label, text;
  final int index;
  final bool enabled, busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = [const Color(0xFF9B86FF), const Color(0xFFFFC857),
      const Color(0xFF48C9A0), const Color(0xFF63C9F2)];
    final color = colors[index % colors.length];
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(17),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: color.withValues(alpha: enabled ? .38 : .16)),
            gradient: LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft,
              colors: [color.withValues(alpha: enabled ? .10 : .035), AppTheme.surface]),
          ),
          child: Row(children: [
            Container(width: 35, height: 35, alignment: Alignment.center,
              decoration: BoxDecoration(color: color.withValues(alpha: .17), borderRadius: BorderRadius.circular(11)),
              child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14))),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: TextStyle(
              fontSize: 13, height: 1.55, fontWeight: FontWeight.w700,
              color: enabled ? AppTheme.textPrimary : AppTheme.textMuted))),
            const SizedBox(width: 8),
            Icon(enabled ? Icons.arrow_back_ios_new_rounded : Icons.lock_outline_rounded,
              size: 14, color: enabled ? color : AppTheme.textMuted),
          ]),
        ),
      ),
    );
  }
}

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.matchId});
  final String matchId;
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final _client = Supabase.instance.client;
  Timer? _timer;
  Timer? _socialMessageTimer;
  Map<String, dynamic>? _incomingSocialMessage;
  bool _socialSending = false;
  Map<String, dynamic>? _data;
  bool _loading = true, _busy = false, _refreshing = false;
  String? _powerupQuestionId;
  Map<String, dynamic> _powerupState = {};
  String? _error;
  final Map<String, String?> _playerFrames = {};
  final Map<String, bool> _playerShams = {};
  final Map<String, String?> _playerEntranceEffects = {};
  Map<String, dynamic>? _matchReward;
  Map<String, dynamic>? _teamMatchOverview;
  Map<String, Map<String, dynamic>> _teamClanLooks = {};
  String _teamClanLookSignature = '';
  bool _rewardLoaded = false;
  Map<String, dynamic>? _powerupSummary;
  bool _powerupSummaryLoaded = false;
  String _framesRosterSignature = '';
  Duration _serverOffset = Duration.zero;
  DateTime? _lastPresencePing;
  String get _uid => _client.auth.currentUser!.id;
  bool get _isBattle => _data?['mode'] == 'battle';
  bool get _isDuel => _data?['mode'] == 'duel';

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _socialMessageTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = await _client.rpc('get_match_state',
          params: {'p_match_id': widget.matchId});
      final value = Map<String, dynamic>.from(result as Map);
      Map<String, dynamic>? teamOverview;
      try {
        final teamResult = await _client.rpc('get_clan_team_match_overview',
            params: {'p_match_id': widget.matchId});
        if (teamResult is Map) teamOverview = Map<String, dynamic>.from(teamResult);
      } catch (_) {
        teamOverview = null;
      }
      Map<String, Map<String, dynamic>>? updatedClanLooks;
      if (teamOverview != null) {
        final clanIds = [teamOverview['clan_a_id'], teamOverview['clan_b_id']]
            .where((id) => id != null).map((id) => id.toString()).toSet().toList()..sort();
        final clanSignature = clanIds.join('|');
        if (clanSignature != _teamClanLookSignature) {
          updatedClanLooks = {};
          if (clanIds.isNotEmpty) {
            try {
              final looks = await _client.rpc('get_public_clan_cosmetics',
                  params: {'p_clan_ids': clanIds});
              if (looks is List) {
                for (final raw in looks.whereType<Map>()) {
                  final item = Map<String, dynamic>.from(raw);
                  final id = item['clan_id']?.toString();
                  if (id != null) updatedClanLooks[id] = item;
                }
              }
            } catch (_) {}
          }
          _teamClanLookSignature = clanSignature;
        }
      }
      final matchPlayers = List<Map<String, dynamic>>.from(value['players'] ?? const []);
      final rosterSignature = matchPlayers.map((p) => p['user_id']?.toString() ?? '').toList()..sort();
      final signature = rosterSignature.join('|');
      if (signature != _framesRosterSignature) {
        final frames = await Future.wait(rosterSignature.where((id) => id.isNotEmpty).map((id) async {
          try {
            final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
            return MapEntry(id, (cosmetics as Map)['profile_frame_key']?.toString());
          } catch (_) {
            return MapEntry<String, String?>(id, null);
          }
        }));
        _playerFrames
          ..clear()
          ..addEntries(frames);
        final shams = await Future.wait(rosterSignature.where((id) => id.isNotEmpty).map((id) async {
          try {
            final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
            return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams');
          } catch (_) { return MapEntry<String, bool>(id, false); }
        }));
        _playerShams..clear()..addEntries(shams);
        final entranceEffects = await Future.wait(rosterSignature.where((id) => id.isNotEmpty).map((id) async {
          try {
            final cosmetics = await _client.rpc('get_public_player_cosmetics', params: {'p_user_id': id});
            return MapEntry(id, (cosmetics as Map)['entrance_effect_key']?.toString());
          } catch (_) {
            return MapEntry<String, String?>(id, null);
          }
        }));
        _playerEntranceEffects
          ..clear()
          ..addEntries(entranceEffects);
        _framesRosterSignature = signature;
      }
      final matchStatus = value['status']?.toString();
      Map<String, dynamic>? incomingSocialMessage;
      if (value['mode'] == 'duel' && matchStatus == 'in_progress') {
        try {
          final socialResult = await _client.rpc('get_my_duel_social_messages', params: {'p_match_id': widget.matchId});
          if (socialResult is List && socialResult.isNotEmpty && socialResult.last is Map) {
            incomingSocialMessage = Map<String, dynamic>.from(socialResult.last as Map);
          }
        } catch (_) {}
      }
      final currentQuestion = value['current_question'];
      final currentQuestionId = currentQuestion is Map ? currentQuestion['id']?.toString() : null;
      Map<String, dynamic>? updatedPowerupState;
      if (value['mode'] == 'duel' && matchStatus == 'in_progress' && currentQuestionId != null && currentQuestionId != _powerupQuestionId) {
        try {
          final powerupResult = await _client.rpc('get_my_match_powerup_state', params: {
            'p_match_id': widget.matchId, 'p_question_id': currentQuestionId,
          });
          updatedPowerupState = Map<String, dynamic>.from(powerupResult as Map);
          _powerupQuestionId = currentQuestionId;
        } catch (_) {
          updatedPowerupState = {'inventory': {}, 'removed_option_ids': [], 'used_item_keys': [], 'skipped': false};
          _powerupQuestionId = currentQuestionId;
        }
      } else if (currentQuestionId == null || matchStatus != 'in_progress') {
        _powerupQuestionId = null;
        updatedPowerupState = {};
      }
      Map<String, dynamic>? reward;
      if (matchStatus == 'completed' && !_rewardLoaded) {
        try {
          final rewardResult = await _client.rpc('get_my_match_reward',
              params: {'p_match_id': widget.matchId});
          reward = Map<String, dynamic>.from(rewardResult as Map);
          _rewardLoaded = true;
        } catch (_) {
          // Keep retrying on the next refresh if the reward summary is temporarily unavailable.
        }
      }
      Map<String, dynamic>? powerupSummary;
      if (matchStatus == 'completed' && value['mode'] == 'duel' && !_powerupSummaryLoaded) {
        try {
          final summaryResult = await _client.rpc('get_my_match_powerup_summary',
              params: {'p_match_id': widget.matchId});
          powerupSummary = Map<String, dynamic>.from(summaryResult as Map);
          _powerupSummaryLoaded = true;
        } catch (_) {
          // Retry on a later refresh if the personal usage summary is unavailable.
        }
      }
      final now = DateTime.now();
      if ((matchStatus == 'countdown' || matchStatus == 'in_progress') &&
          (_lastPresencePing == null ||
              now.difference(_lastPresencePing!) >= const Duration(seconds: 10))) {
        _lastPresencePing = now;
        try {
          await _client.rpc('match_presence_heartbeat',
              params: {'p_match_id': widget.matchId});
        } catch (_) {
          // A missed heartbeat is handled as a soft integrity signal, not a match failure.
        }
      }
      final server = DateTime.tryParse(value['server_now']?.toString() ?? '');
      if (server != null) {
        _serverOffset = server.toUtc().difference(DateTime.now().toUtc());
      }
      if (mounted) setState(() {
        _data = value;
        if (incomingSocialMessage != null) {
          _incomingSocialMessage = incomingSocialMessage;
          _socialMessageTimer?.cancel();
          _socialMessageTimer = Timer(const Duration(seconds: 8), () {
            if (mounted) setState(() => _incomingSocialMessage = null);
          });
        }
        if (updatedPowerupState != null) _powerupState = updatedPowerupState;
        _teamMatchOverview = teamOverview;
        if (updatedClanLooks != null) _teamClanLooks = updatedClanLooks;
        if (reward != null) _matchReward = reward;
        if (powerupSummary != null) _powerupSummary = powerupSummary;
        _loading = false;
        _error = null;
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() {
        _loading = false;
        _error = e.code == '42501'
            ? 'این مسابقه به حساب کاربری تو تعلق ندارد.'
            : 'دریافت وضعیت مسابقه انجام نشد.';
      });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = 'ارتباط با سرور برقرار نشد.'; });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _ready() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('set_match_ready', params: {'p_match_id': widget.matchId});
      await _refresh();
    } on PostgrestException catch (e) {
      if (mounted) {
        final msg = e.code == '55000'
            ? 'تعداد سؤال‌های تأییدشده برای شروع کافی نیست.'
            : e.code == '23514' && _isBattle
                ? 'برای شروع نبرد، حداقل سه بازیکن باید در اتاق باشند.'
                : 'ثبت آمادگی انجام نشد.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answer(String qid, String oid) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('submit_match_answer', params: {
        'p_match_id': widget.matchId,
        'p_question_id': qid,
        'p_selected_option_id': oid,
      });
      await _refresh();
    } on PostgrestException catch (e) {
      if (mounted) {
        final msg = e.code == '57014'
            ? 'زمان پاسخ به این سؤال تمام شده است.'
            : e.code == '23505'
                ? 'پاسخ این سؤال قبلاً ثبت شده است.'
                : 'ثبت پاسخ انجام نشد.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
      await _refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _usePowerup(String itemKey) async {
    final question = _data?['current_question'];
    if (!_isDuel || question is! Map || _busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('use_match_powerup', params: {
        'p_match_id': widget.matchId,
        'p_question_id': question['id'].toString(),
        'p_item_key': itemKey,
      });
      final state = await _client.rpc('get_my_match_powerup_state', params: {
        'p_match_id': widget.matchId,
        'p_question_id': question['id'].toString(),
      });
      if (mounted) setState(() => _powerupState = Map<String, dynamic>.from(state as Map));
      if (mounted) {
        final label = switch (itemKey) {
          'remove_two_options' => 'دو گزینه اشتباه حذف شدند.',
          'question_hint' => 'یک گزینه اشتباه حذف شد.',
          'skip_question' => 'از این سؤال عبور کردی.',
          _ => 'ابزار استفاده شد.',
        };
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
      }
      await _refresh();
    } on PostgrestException catch (e) {
      if (mounted) {
        final message = e.code == '22003' ? 'تعداد این ابزار در موجودی تو کافی نیست.'
          : e.code == '55000' ? 'برای این سؤال قبلاً پاسخ ثبت شده یا از آن عبور کرده‌ای.'
          : e.code == '57014' ? 'زمان این سؤال تمام شده است.'
          : 'استفاده از ابزار انجام نشد.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fa(Object? v) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (v?.toString() ?? '۰').split('').map((c) {
      final i = en.indexOf(c);
      return i < 0 ? c : fa[i];
    }).join();
  }

  DateTime? _date(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    return d?.toUtc();
  }

  Future<void> _openDuelSocialMessage(Map<String, dynamic> opponent) async {
    if (!_isDuel || _data?['status'] != 'in_progress' || _socialSending) return;
    final targetId = opponent['user_id']?.toString();
    if (targetId == null || targetId.isEmpty || targetId == _uid) return;
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1B2038),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('ارتباط با حریف', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('برای ' + (opponent['display_name']?.toString() ?? 'حریف') + ' درخواست دوستی بفرست و یک پیام کوتاه ۲۵ حرفی همراهش کن.',
              style: const TextStyle(color: Color(0xFFB8C0D8), fontSize: 12, height: 1.8)),
            const SizedBox(height: 14),
            TextField(controller: controller, autofocus: true, maxLength: 25,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              onChanged: (_) => setDialogState(() {}),
              decoration: InputDecoration(hintText: 'مثلاً بازی خوبی بود!',
                counterText: controller.text.characters.length.toString() + ' از ۲۵',
                filled: true, fillColor: Colors.white.withValues(alpha: .055),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: Color(0xFF9D8BFF))))),
            const SizedBox(height: 4),
            const Text('درخواست دوستی و پیام با هم ارسال می‌شوند.',
              style: TextStyle(color: Color(0xFF7CE3C9), fontSize: 10, fontWeight: FontWeight.w700)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton.icon(onPressed: controller.text.trim().isEmpty ? null : () => Navigator.pop(dialogContext, controller.text.trim()),
              icon: const Icon(Icons.send_rounded, size: 16), label: const Text('ارسال برای حریف')),
          ],
        ),
      ),
    );
    if (message == null || message.isEmpty || !mounted) { controller.dispose(); return; }
    setState(() => _socialSending = true);
    try {
      final result = await _client.rpc('send_duel_social_message', params: {
        'p_match_id': widget.matchId, 'p_target_user_id': targetId, 'p_message': message,
      });
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      final feedback = switch (data['friend_status']?.toString()) {
        'already_friends' => 'پیامت ارسال شد. شما از قبل دوست هستید.',
        'request_pending' => 'پیامت ارسال شد. درخواست دوستی قبلاً فرستاده شده بود.',
        'accepted' => 'پیامت ارسال شد و درخواست دوستی متقابل پذیرفته شد.',
        _ => 'درخواست دوستی و پیام برای حریف ارسال شد.',
      };
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(feedback)));
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.code == '23505' ? 'در این مسابقه قبلاً برای این حریف پیام فرستاده‌ای.' : 'ارسال درخواست و پیام انجام نشد.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')));
    } finally {
      controller.dispose();
      if (mounted) setState(() => _socialSending = false);
    }
  }

  Widget _incomingSocialMessageCard() {
    final item = _incomingSocialMessage;
    if (item == null) return const SizedBox.shrink();
    return AnimatedSwitcher(duration: const Duration(milliseconds: 420),
      transitionBuilder: (child, animation) => FadeTransition(opacity: animation,
        child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, -.12), end: Offset.zero).animate(animation), child: child)),
      child: Container(key: ValueKey(item['id']?.toString() ?? item['created_at']?.toString()),
        margin: const EdgeInsets.only(bottom: 13), padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(19),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF59448D), Color(0xFF263D62), Color(0xFF18243B)]),
          border: Border.all(color: const Color(0xFFD4B5FF).withValues(alpha: .7), width: 1.2),
          boxShadow: [BoxShadow(color: const Color(0xFF9D8BFF).withValues(alpha: .24), blurRadius: 24, spreadRadius: 1),
            BoxShadow(color: const Color(0xFF55D9C0).withValues(alpha: .10), blurRadius: 12)]),
        child: Row(children: [
          Container(width: 43, height: 43, decoration: const BoxDecoration(shape: BoxShape.circle,
            gradient: LinearGradient(colors: [Color(0xFFFFD166), Color(0xFFB47AFF)])),
            child: const Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF241B3B), size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFD166), size: 13),
              const SizedBox(width: 5), const Text('پیام ویژه حریف',
                style: TextStyle(color: Color(0xFFFFDFA0), fontSize: 10, fontWeight: FontWeight.w900)),
              const Spacer(), Text(item['sender_name']?.toString() ?? 'حریف',
                style: const TextStyle(color: Colors.white70, fontSize: 10))]),
            const SizedBox(height: 5),
            Text(item['message']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.6, fontWeight: FontWeight.w900)),
          ])),
          const SizedBox(width: 5), const Icon(Icons.bolt_rounded, color: Color(0xFFFFD166), size: 19),
        ])),
    );
  }

  List<Map<String, dynamic>> get _players =>
      List<Map<String, dynamic>>.from(_data?['players'] ?? const []);
  Map<String, dynamic>? get _me {
    for (final p in _players) {
      if (p['user_id'] == _uid) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final status = _data?['status']?.toString() ?? 'waiting';
    return Scaffold(
      appBar: AppBar(
        title: Text(_isBattle ? 'نبرد گروهی' : 'دوئل دوستانه'),
        leading: IconButton(
          tooltip: _isBattle && status == 'waiting' ? 'خروج از اتاق' : 'بازگشت',
          onPressed: _isBattle && status == 'waiting'
              ? _leaveBattleRoom
              : status == 'completed'
                  ? () => context.go('/')
                  : () async {
                      final popped = await Navigator.of(context).maybePop();
                      if (!popped && mounted) context.go('/');
                    },
          icon: Icon(_isBattle && status == 'waiting'
              ? Icons.logout_rounded
              : Icons.arrow_back_rounded),
        ),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!), TextButton(onPressed: _refresh, child: const Text('تلاش دوباره'))]))
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    _scoreboard(),
                     if (_incomingSocialMessage != null) _incomingSocialMessageCard(),
                    if (_teamMatchOverview != null) ...[
                      const SizedBox(height: 12),
                      _teamMatchBanner(),
                    ],
                    const SizedBox(height: 16),
                    if (status == 'waiting') _lobby()
                    else if (status == 'countdown') _countdown()
                    else if (status == 'in_progress') _question()
                    else if (status == 'completed') _results()
                    else Card(child: Padding(padding: const EdgeInsets.all(20),
                      child: Text(
                        status == 'cancelled'
                            ? 'این اتاق توسط میزبان لغو شد.'
                            : 'وضعیت مسابقه: ' + status,
                        textAlign: TextAlign.center,
                      ))),
                  ]),
                ),
    );
  }

  String? _clanIdForPlayer(Object? userId) {
    final raw = _teamMatchOverview?['teams'];
    if (raw is! List) return null;
    for (final item in raw) {
      if (item is Map && item['user_id']?.toString() == userId?.toString()) {
        return item['clan_id']?.toString();
      }
    }
    return null;
  }

  String? _clanLabelForPlayer(Object? userId) {
    final raw = _teamMatchOverview?['teams'];
    if (raw is! List) return null;
    for (final item in raw) {
      if (item is Map && item['user_id']?.toString() == userId?.toString()) {
        final clanId = item['clan_id']?.toString();
        if (clanId == _teamMatchOverview?['clan_a_id']?.toString()) {
          return '[${_teamMatchOverview?['clan_a_tag']}]';
        }
        if (clanId == _teamMatchOverview?['clan_b_id']?.toString()) {
          return '[${_teamMatchOverview?['clan_b_tag']}]';
        }
      }
    }
    return null;
  }

  List<Color> _teamClanBannerColors(Object? clanId) {
    final key = _teamClanLooks[clanId?.toString()]?['banner_key']?.toString();
    return switch (key) {
      'banner_crimson_dynasty' => [const Color(0xFF8F2638), const Color(0xFF3D1D35)],
      'banner_void_empire' => [const Color(0xFF522B86), const Color(0xFF211A45)],
      'banner_celestial_reign' => [const Color(0xFF78602C), const Color(0xFF343052)],
      _ => [const Color(0xFF343052), const Color(0xFF25233F)],
    };
  }

  Widget _teamClanIdentity(String name, String tag, Object? clanId, int count) {
    final look = _teamClanLooks[clanId?.toString()];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(colors: _teamClanBannerColors(clanId)),
        border: Border.all(color: look?['banner_key'] != null
            ? const Color(0xFFFFD166).withValues(alpha:.5)
            : const Color(0xFF66708B).withValues(alpha:.25)),
      ),
      child: Column(children: [
        if (look?['flag_key'] != null) const Icon(Icons.flag_rounded, color: Color(0xFFFFD166), size: 15),
        Text('$name [$tag]', textAlign: TextAlign.center, maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10)),
        Text('${_fa(count)} بازیکن', style: const TextStyle(color: AppTheme.textMuted, fontSize: 8)),
        if (look?['entrance_key'] == 'entrance_united') const Padding(padding:EdgeInsets.only(top:3),child:Text('ورود متحد',style:TextStyle(color:Color(0xFFFFD166),fontSize:8,fontWeight:FontWeight.w900))),
      ]),
    );
  }

  Widget _teamMatchBanner() {
    final team = _teamMatchOverview;
    if (team == null) return const SizedBox.shrink();
    final teams = team['teams'] is List
        ? List<Map<String, dynamic>>.from((team['teams'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)))
        : <Map<String, dynamic>>[];
    final aId = team['clan_a_id']?.toString();
    final bId = team['clan_b_id']?.toString();
    final aPlayers = teams.where((p) => p['clan_id']?.toString() == aId).toList();
    final bPlayers = teams.where((p) => p['clan_id']?.toString() == bId).toList();
    final aScore = (team['clan_a_score'] as num?)?.toInt() ?? 0;
    final bScore = (team['clan_b_score'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF342A60), Color(0xFF1C263F)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .35)),
      ),
      child: Column(children: [
        const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.shield_moon_rounded, color: Color(0xFFFFD166), size: 17),
          SizedBox(width: 7),
          Text('نبرد مستقیم کلن‌ها', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _teamClanIdentity(team['clan_a_name']?.toString() ?? 'کلن اول',
            team['clan_a_tag']?.toString() ?? '', aId, aPlayers.length)),
          Text('${_fa(aScore)} : ${_fa(bScore)}',
            style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900, fontSize: 20)),
          Expanded(child: _teamClanIdentity(team['clan_b_name']?.toString() ?? 'کلن دوم',
            team['clan_b_tag']?.toString() ?? '', bId, bPlayers.length)),
        ]),
        if (_data?['status'] == 'completed') ...[
          const SizedBox(height: 8),
          Text(team['winner_clan_id'] == null ? 'نتیجه: مساوی' :
            (team['winner_clan_id'].toString() == aId ? 'پیروزی ${team['clan_a_name']}' : 'پیروزی ${team['clan_b_name']}'),
            style: const TextStyle(color: Color(0xFFFFD166), fontWeight: FontWeight.w900)),
        ],
      ]),
    );
  }

  Widget _scoreboard() {
    final rankedPlayers = [..._players];
    rankedPlayers.sort((a, b) {
      final score = ((b['score'] as num?)?.toInt() ?? 0)
          .compareTo((a['score'] as num?)?.toInt() ?? 0);
      if (score != 0) return score;
      final correct = ((b['correct_answers'] as num?)?.toInt() ?? 0)
          .compareTo((a['correct_answers'] as num?)?.toInt() ?? 0);
      if (correct != 0) return correct;
      return ((a['response_time_ms'] as num?)?.toInt() ?? 0)
          .compareTo((b['response_time_ms'] as num?)?.toInt() ?? 0);
    });
    final columns = rankedPlayers.length >= 5 ? 4 : (rankedPlayers.length >= 3 ? 3 : 2);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: columns == 4 ? .78 : .9,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final player in rankedPlayers)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: player['user_id'] == _uid
                        ? AppTheme.accent.withValues(alpha: .55)
                        : const Color(0xFF35415F),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: EdgeInsets.all(_teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == null ? 0 : 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: _teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == null
                            ? null
                            : Border.all(
                                color: _teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == 'frame_clan_sovereign'
                                    ? const Color(0xFFFFD166) : const Color(0xFFB69AFF),
                                width: 2),
                      ),
                      child: PremiumProfileFrame(
                        frameKey: _playerFrames[player['user_id']?.toString()],
                        size: columns == 4 ? 36 : 44,
                        child: _MatchPlayerAvatar(
                          name: player['display_name']?.toString() ?? 'بازیکن',
                          avatarPath: player['avatar_path']?.toString(),
                          size: columns == 4 ? 36 : 44,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ShamsName(
                      name: player['display_name']?.toString() ?? 'بازیکن',
                      equipped: _playerShams[player['user_id']?.toString()] == true,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    if (_teamMatchOverview != null) Text(
                      _clanLabelForPlayer(player['user_id']) ?? '',
                      style: const TextStyle(color: Color(0xFFFFD166), fontSize: 9, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _fa(player['score']),
                      style: const TextStyle(
                        color: AppTheme.accent,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      _fa(player['correct_answers']) + ' پاسخ صحیح',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 9),
                    ),
                    if (_isDuel && _data?['status'] == 'in_progress' && player['user_id']?.toString() != _uid)
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: SizedBox(height: 29,
                          child: OutlinedButton.icon(
                            onPressed: _socialSending ? null : () => _openDuelSocialMessage(player),
                            icon: const Icon(Icons.person_add_alt_1_rounded, size: 12),
                            label: const Text('دوستی + پیام', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 7),
                              foregroundColor: const Color(0xFFFFD166),
                              side: BorderSide(color: const Color(0xFFFFD166).withValues(alpha: .45)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ),
                    if (_data?['status'] == 'waiting')
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          player['is_ready'] == true ? 'آماده' : 'در انتظار',
                          style: TextStyle(
                            color: player['is_ready'] == true
                                ? const Color(0xFF35C98A)
                                : AppTheme.textMuted,
                            fontSize: 9,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _leaveBattleRoom() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('leave_battle_room',
          params: {'p_match_id': widget.matchId});
      if (mounted) Navigator.of(context).maybePop();
    } on PostgrestException catch (error) {
      if (mounted) {
        final message = error.code == '55000'
            ? 'بعد از شروع مسابقه نمی‌توان از اتاق خارج شد.'
            : 'خروج از اتاق انجام نشد.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyRoomCode() async {
    final code = _data?['room_code']?.toString();
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('کد اتاق کپی شد. برای دوستانت بفرست.')),
      );
    }
  }

  Future<void> _shareBattleRoomToClan() async {
    if (!_isBattle || _data?['status'] != 'waiting' || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await _client.rpc('share_battle_room_to_clan',
          params: {'p_match_id': widget.matchId});
      final data = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
      if (mounted) {
        final clanName = data['clan_name']?.toString() ?? 'کلن';
        final already = data['already_shared'] == true;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(already
              ? 'دعوت این اتاق قبلاً در چت $clanName منتشر شده است.'
              : 'دعوت اتاق با موفقیت در چت $clanName منتشر شد.'),
        ));
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        final message = e.code == 'P0002'
            ? 'برای اشتراک‌گذاری باید عضو یک کلن باشی.'
            : e.code == '42501'
                ? 'فقط سازنده اتاق می‌تواند آن را در کلن منتشر کند.'
                : 'اشتراک‌گذاری اتاق انجام نشد.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _lobby() {
    final ready = _me?['is_ready'] == true;
    final readyCount = _players.where((p) => p['is_ready'] == true).length;
    final maxPlayers = (_data?['max_players'] as num?)?.toInt() ?? 2;
    final enoughPlayers = !_isBattle || _players.length >= 3;
    final roomCode = _data?['room_code']?.toString() ?? '------';
    final emptySlots = (maxPlayers - _players.length).clamp(0, maxPlayers);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF174E55), Color(0xFF292653), Color(0xFF171E35)]),
          border: Border.all(color: const Color(0xFF39D6AE).withValues(alpha: .36)),
          boxShadow: [BoxShadow(color: const Color(0xFF16A78A).withValues(alpha: .10),
            blurRadius: 22, offset: const Offset(0, 8))],
        ),
        child: Column(children: [
          Row(children: [
            Container(width: 46, height: 46, decoration: BoxDecoration(
              color: const Color(0xFF39D6AE).withValues(alpha: .15),
              borderRadius: BorderRadius.circular(15)),
              child: const Icon(Icons.meeting_room_rounded, color: Color(0xFF7CE3C9), size: 26)),
            const SizedBox(width: 11),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('اتاق انتظار مسابقه', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              SizedBox(height: 3),
              Text('بازیکنان را دعوت کن و آماده شو', style: TextStyle(color: Color(0xFFB7C8D1), fontSize: 10)),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: const Color(0xFFFFC857).withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFFFC857).withValues(alpha: .3))),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.hourglass_top_rounded, color: Color(0xFFFFC857), size: 14),
                SizedBox(width: 5),
                Text('در انتظار', style: TextStyle(color: Color(0xFFFFD77D), fontSize: 10, fontWeight: FontWeight.w800)),
              ])),
          ]),
          if (_isBattle) ...[
            const SizedBox(height: 19),
            Container(
              width: double.infinity, padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF10182B).withValues(alpha: .75),
                borderRadius: BorderRadius.circular(17), border: Border.all(color: Colors.white.withValues(alpha: .07))),
              child: Column(children: [
                const Text('کد اختصاصی دعوت', style: TextStyle(color: Color(0xFFB7C8D1), fontSize: 11)),
                const SizedBox(height: 7),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SelectableText(roomCode, style: const TextStyle(fontSize: 29, letterSpacing: 7,
                    fontWeight: FontWeight.w900, color: Color(0xFF7CE3C9))),
                  IconButton(tooltip: 'کپی کد اتاق', onPressed: _copyRoomCode,
                    icon: const Icon(Icons.copy_rounded, color: Color(0xFF7CE3C9))),
                ]),
                const Text('کد را برای دوستانت بفرست تا وارد اتاق شوند.',
                  style: TextStyle(color: Color(0xFF9EABC5), fontSize: 10)),
              ]),
            ),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _shareBattleRoomToClan,
                icon: const Icon(Icons.forum_rounded, size: 17),
                label: const Text('اشتراک‌گذاری اتاق در چت کلن'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFFD166),
                  side: BorderSide(color: const Color(0xFFFFD166).withValues(alpha: .55)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              )),
          ] else ...[
            const SizedBox(height: 14),
            Text('این مسابقه شامل ${_fa(_data?['question_count'])} سؤال است.',
              style: const TextStyle(color: Color(0xFFD0D2E5))),
          ],
          const SizedBox(height: 17),
          Row(children: [
            _LobbyStat(value: '${_fa(_players.length)}/${_fa(maxPlayers)}', label: 'بازیکن حاضر', icon: Icons.groups_rounded),
            const SizedBox(width: 8),
            _LobbyStat(value: _fa(readyCount), label: 'آماده', icon: Icons.check_circle_rounded),
            const SizedBox(width: 8),
            _LobbyStat(value: _fa(emptySlots), label: 'جای خالی', icon: Icons.person_add_alt_1_rounded),
          ]),
        ]),
      ),
      const SizedBox(height: 19),
      Row(children: [
        const Icon(Icons.groups_2_rounded, color: AppTheme.accent, size: 21),
        const SizedBox(width: 8),
        const Expanded(child: Text('ترکیب بازیکنان', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        Text('${_fa(_players.length)} از ${_fa(maxPlayers)}',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
      ]),
      const SizedBox(height: 10),
      for (var i = 0; i < _players.length; i++)
        _LobbyPlayerTile(
          key: ValueKey(_players[i]['user_id']?.toString() ?? i),
          player: _players[i],
          isMe: _players[i]['user_id'] == _uid,
          index: i,
          entranceEffectKey: _playerEntranceEffects[_players[i]['user_id']?.toString()],
          shamsEquipped: _playerShams[_players[i]['user_id']?.toString()] == true,
        ),
      for (var i = 0; i < emptySlots; i++)
        _LobbyEmptySlot(index: _players.length + i + 1),
      const SizedBox(height: 15),
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF35415F))),
        child: Column(children: [
          Row(children: [
            Icon(ready ? Icons.verified_rounded : Icons.pending_actions_rounded,
              color: ready ? const Color(0xFF39D6AE) : AppTheme.accent, size: 22),
            const SizedBox(width: 9),
            Expanded(child: Text(
              ready ? 'آمادگی تو ثبت شده است' : 'هنوز آماده شروع نیستی؟',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
          ]),
          const SizedBox(height: 7),
          Text(
            !enoughPlayers
              ? 'برای شروع نبرد گروهی حداقل سه بازیکن باید وارد اتاق شوند.'
              : ready
                ? 'منتظر ثبت آمادگی سایر بازیکنان بمان. با آماده‌شدن همه، مسابقه آغاز می‌شود.'
                : 'وقتی آماده‌ای، دکمه زیر را بزن. شروع مسابقه پس از آمادگی همه بازیکنان انجام می‌شود.',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7)),
          const SizedBox(height: 13),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _busy || ready || !enoughPlayers ? null : _ready,
            icon: _busy ? const SizedBox(width: 17, height: 17,
              child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(ready ? Icons.check_circle_rounded : Icons.flash_on_rounded),
            label: Text(_busy ? 'در حال ثبت آمادگی...' : ready ? 'آمادگی ثبت شده' : 'من آماده‌ام'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF168D76),
              foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFF26364A),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          )),
        ]),
      ),
      const SizedBox(height: 8),
      if (_isBattle)
        TextButton.icon(onPressed: _busy ? null : _leaveBattleRoom,
          icon: const Icon(Icons.logout_rounded, size: 17), label: const Text('خروج از اتاق')),
    ]);
  }

  Widget _countdown() {
    final start = _date(_data?['starts_at']);
    final left = start == null ? 3 :
      start.difference(DateTime.now().toUtc().add(_serverOffset)).inSeconds.clamp(0,3);
    return Card(child: Padding(padding: const EdgeInsets.all(28), child: Column(children: [
      const Icon(Icons.timer_rounded, size: 48, color: AppTheme.accent),
      const SizedBox(height: 12),
      const Text('مسابقه تا لحظاتی دیگر آغاز می‌شود'),
      Text(_fa(left), style: const TextStyle(fontSize: 42,
        color: AppTheme.accent, fontWeight: FontWeight.w900)),
    ])));
  }

  Widget _buildMatchPowerups(Map<String, dynamic> question, bool answered, int secondsLeft) {
    final inventory = Map<String, dynamic>.from(_powerupState['inventory'] ?? const {});
    final used = List<String>.from(_powerupState['used_item_keys'] ?? const []);
    final tools = [
      ('remove_two_options', 'حذف دو گزینه', Icons.filter_2_rounded),
      ('question_hint', 'راهنمایی', Icons.lightbulb_rounded),
      ('skip_question', 'عبور از سؤال', Icons.skip_next_rounded),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppTheme.primary.withValues(alpha: .3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.bolt_rounded, color: AppTheme.accent, size: 18),
          const SizedBox(width: 6),
          const Expanded(child: Text('ابزارهای کمکی دوئل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12))),
          Text('فقط برای شما', style: TextStyle(color: AppTheme.textMuted, fontSize: 9)),
        ]),
        const SizedBox(height: 9),
        Wrap(spacing: 7, runSpacing: 7, children: tools.map((tool) {
          final key = tool.$1;
          final count = (inventory[key] as num?)?.toInt() ?? 0;
          final alreadyUsed = used.contains(key);
          final enabled = !answered && !_busy && secondsLeft > 0 && count > 0 && !alreadyUsed;
          return ActionChip(
            avatar: Icon(tool.$3, size: 16, color: enabled ? AppTheme.accent : AppTheme.textMuted),
            label: Text('${tool.$2}  ${_fa(count)}'),
            onPressed: enabled ? () => _usePowerup(key) : null,
            backgroundColor: AppTheme.primary.withValues(alpha: enabled ? .16 : .06),
            side: BorderSide(color: enabled ? AppTheme.accent.withValues(alpha: .45) : Colors.white12),
            labelStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: enabled ? Colors.white : AppTheme.textMuted),
          );
        }).toList()),
        if (inventory.values.every((v) => (v as num?)?.toInt() == 0))
          const Padding(padding: EdgeInsets.only(top: 5), child: Text('برای استفاده از این ابزارها، ابتدا از فروشگاه خرید کن.', style: TextStyle(color: AppTheme.textMuted, fontSize: 10))),
      ]),
    );
  }

  Widget _question() {
    final raw = _data?['current_question'];
    if (raw is! Map) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(24)),
        child: const Column(children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('در حال آماده‌سازی سؤال بعدی...', style: TextStyle(color: AppTheme.textMuted)),
        ]),
      );
    }
    final q = Map<String, dynamic>.from(raw);
    final opts = List<Map<String, dynamic>>.from(q['options'] ?? const []);
    final removedIds = List<String>.from(_powerupState['removed_option_ids'] ?? const []);
    opts.removeWhere((option) => removedIds.contains(option['id']?.toString()));
    final answered = q['has_answered'] == true;
    final left = (q['seconds_remaining'] as num?)?.toInt() ?? 0;
    final total = (_data?['per_question_seconds'] as num?)?.toInt() ?? 15;
    final progress = (left / total).clamp(0.0, 1.0).toDouble();
    final danger = left <= 5;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF35316F), Color(0xFF1B233D)]),
          border: Border.all(color: AppTheme.primary.withValues(alpha: .42)),
        ),
        child: Column(children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.quiz_rounded, color: AppTheme.accent, size: 16),
                const SizedBox(width: 6),
                Text('سؤال ${_fa(q['position'])} از ${_fa(_data?['question_count'])}',
                  style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 12)),
              ]),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: (danger ? Colors.redAccent : AppTheme.accent).withValues(alpha: .13),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (danger ? Colors.redAccent : AppTheme.accent).withValues(alpha: .35)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.timer_rounded, color: danger ? Colors.redAccent : AppTheme.accent, size: 17),
                const SizedBox(width: 5),
                Text('${_fa(left)} ثانیه', style: TextStyle(
                  color: danger ? Colors.redAccent : AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 15),
          ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
            value: progress, minHeight: 8,
            backgroundColor: Colors.white.withValues(alpha: .08),
            color: danger ? Colors.redAccent : AppTheme.accent,
          )),
          const SizedBox(height: 19),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(17, 22, 17, 22),
            decoration: BoxDecoration(
              color: const Color(0xFF11182B).withValues(alpha: .72),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: .07)),
            ),
            child: Column(children: [
              const Icon(Icons.psychology_alt_rounded, color: AppTheme.accent, size: 27),
              const SizedBox(height: 12),
              Text(q['prompt_fa']?.toString() ?? '', textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, height: 1.85, fontWeight: FontWeight.w900)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 17),
      if (_isDuel) _buildMatchPowerups(q, answered, left),
      if (_isDuel) const SizedBox(height: 13),
      Row(children: [
        const Text('یک گزینه را انتخاب کن', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        const Spacer(),
        Text(answered ? 'پاسخ ثبت شد' : 'انتخاب پاسخ',
          style: TextStyle(fontSize: 11, color: answered ? const Color(0xFF35C98A) : AppTheme.textMuted)),
      ]),
      const SizedBox(height: 11),
      for (var i = 0; i < opts.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _MatchAnswerOption(
            label: _fa(opts[i]['option_key']),
            text: opts[i]['text_fa']?.toString() ?? '',
            index: i,
            enabled: !answered && !_busy && left > 0,
            busy: _busy,
            onTap: () => _answer(q['id'].toString(), opts[i]['id'].toString()),
          ),
        ),
      if (answered)
        Container(
          margin: const EdgeInsets.only(top: 5),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF35C98A).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF35C98A).withValues(alpha: .28))),
          child: const Row(children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF35C98A)),
            SizedBox(width: 9),
            Expanded(child: Text('پاسخت ثبت شد. تا نمایش سؤال بعدی آماده بمان!',
              style: TextStyle(color: Color(0xFF69D8A7), fontWeight: FontWeight.w700, fontSize: 12))),
          ]),
        ),
    ]);
  }

  List<Map<String, dynamic>> get _rankedPlayers {
    final players = [..._players];
    players.sort((a, b) {
      final aPlace = (a['placement'] as num?)?.toInt() ?? 999;
      final bPlace = (b['placement'] as num?)?.toInt() ?? 999;
      if (aPlace != bPlace) return aPlace.compareTo(bPlace);
      final aScore = (a['score'] as num?)?.toInt() ?? 0;
      final bScore = (b['score'] as num?)?.toInt() ?? 0;
      return bScore.compareTo(aScore);
    });
    return players;
  }


  Future<void> _reportMatchPlayer(Map<String, dynamic> player) async {
    final reportedId = player['user_id']?.toString();
    if (reportedId == null || reportedId == _uid) return;
    final detailsController = TextEditingController();
    String reason = 'cheating';
    final draft = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('گزارش بازیکن'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('دلیل گزارش را انتخاب کن و در صورت نیاز شواهد را بنویس.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: reason,
                decoration: const InputDecoration(labelText: 'دلیل گزارش'),
                items: const [
                  DropdownMenuItem(value: 'cheating', child: Text('تقلب یا تبانی')),
                  DropdownMenuItem(value: 'abuse', child: Text('رفتار توهین‌آمیز')),
                  DropdownMenuItem(value: 'spam', child: Text('هرزنامه')),
                  DropdownMenuItem(value: 'inappropriate_content', child: Text('محتوای نامناسب')),
                  DropdownMenuItem(value: 'other', child: Text('سایر موارد')),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => reason = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailsController,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'توضیحات و شواهد (اختیاری)',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'reason': reason,
                'details': detailsController.text.trim(),
              }),
              child: const Text('ارسال گزارش'),
            ),
          ],
        ),
      ),
    );
    if (draft == null || !mounted) {
      detailsController.dispose();
      return;
    }
    try {
      await _client.rpc('report_match_player', params: {
        'p_match_id': widget.matchId,
        'p_reported_user_id': reportedId,
        'p_reason': draft['reason'],
        'p_details': draft['details'],
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('گزارش برای بررسی ثبت شد.')),
        );
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        final message = error.code == '23505'
            ? 'قبلاً این بازیکن را در همین مسابقه گزارش کرده‌ای.'
            : 'ثبت گزارش انجام نشد. دوباره تلاش کن.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')),
      );
    } finally {
      detailsController.dispose();
    }
  }

  Widget _results() {
    final winner = _data?['winner_user_id']?.toString();
    String? winnerName;
    for (final player in _players) {
      if (player['user_id'] == winner) winnerName = player['display_name']?.toString();
    }
    final results = List<Map<String, dynamic>>.from(_data?['question_results'] ?? const []);
    final winnerEffect = winner == null ? null : _playerEntranceEffects[winner];
    final winnerFrame = winner == null ? null : _playerFrames[winner];
    final winnerIsMe = winner != null && winner == _uid;
    final title = winner == null
        ? 'رقابت مساوی شد'
        : winnerIsMe ? 'تو قهرمان شدی!' : '${winnerName ?? 'بازیکن برتر'} قهرمان شد';
    final mine = _me;
    final myScore = (mine?['score'] as num?)?.toInt() ?? 0;
    final myCorrect = (mine?['correct_answers'] as num?)?.toInt() ?? 0;
    final myRank = (mine?['placement'] as num?)?.toInt();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [Color(0xFF57449F), Color(0xFF28264F), Color(0xFF182039)]),
          border: Border.all(color: AppTheme.accent.withValues(alpha: .35)),
          boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: .16), blurRadius: 24, offset: const Offset(0, 9))],
        ),
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: .35, end: 1),
            duration: const Duration(milliseconds: 1100),
            curve: Curves.elasticOut,
            builder: (context, scale, child) => Transform.scale(
              scale: scale,
              child: PremiumProfileFrame(
                frameKey: winnerFrame,
                size: 86,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.accent.withValues(alpha: .14),
                    border: Border.all(color: AppTheme.accent.withValues(alpha: .65), width: 1.7),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent.withValues(alpha: .22 * scale.clamp(0, 1)),
                        blurRadius: 22,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    winnerIsMe ? Icons.workspace_premium_rounded : Icons.emoji_events_rounded,
                    color: AppTheme.accent,
                    size: 43,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 13),
          Text(_isBattle ? 'نبرد گروهی به پایان رسید' : 'مسابقه به پایان رسید',
            style: const TextStyle(color: Color(0xFFD8D3F4), fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(title, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Colors.white)),
          if (winnerEffect != null && winnerEffect.isNotEmpty) ...[
            const SizedBox(height: 12),
            _PlayerEntranceEffect(effectKey: winnerEffect),
          ],
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: _ResultMetric(label: 'امتیاز تو', value: _fa(myScore), icon: Icons.stars_rounded)),
            const SizedBox(width: 9),
            Expanded(child: _ResultMetric(label: 'پاسخ صحیح', value: _fa(myCorrect), icon: Icons.check_circle_rounded)),
            const SizedBox(width: 9),
            Expanded(child: _ResultMetric(label: 'رتبه تو', value: myRank == null ? '—' : _fa(myRank), icon: Icons.leaderboard_rounded)),
          ]),
        ]),
      ),
      if (_matchReward != null) ...[
        const SizedBox(height: 17),
        _MatchRewardPanel(
          xp: (_matchReward!['xp_awarded'] as num?)?.toInt() ?? 0,
          coins: (_matchReward!['level_up_coins'] as num?)?.toInt() ?? 0,
          levelBefore: (_matchReward!['level_before'] as num?)?.toInt(),
          levelAfter: (_matchReward!['level_after'] as num?)?.toInt(),
          leveledUp: _matchReward!['leveled_up'] == true,
          formatNumber: _fa,
        ),
      ],
      if (_isDuel && _powerupSummary != null) ...[
        const SizedBox(height: 13),
        _buildPowerupUsageSummary(_powerupSummary!),
      ],
      const SizedBox(height: 22),
      Row(children: [
        const Icon(Icons.military_tech_rounded, color: AppTheme.accent, size: 21),
        const SizedBox(width: 8),
        const Expanded(child: Text('جدول نهایی قهرمانان', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        Text('${_fa(_players.length)} بازیکن', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
      ]),
      const SizedBox(height: 11),
      for (final player in _rankedPlayers) ...[
        _rankingCard(player),
        if (player['user_id'] != _uid)
          Align(alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => _reportMatchPlayer(player),
              icon: const Icon(Icons.flag_outlined, size: 17),
              label: const Text('گزارش این بازیکن'),
            )),
      ],
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0xFF35415F))),
        child: const Row(children: [
          Icon(Icons.menu_book_rounded, color: AppTheme.accent),
          SizedBox(width: 9),
          Expanded(child: Text('پاسخ‌ها و منابع علمی مسابقه',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14))),
        ]),
      ),
      const SizedBox(height: 10),
      for (final result in results) _resultCard(result),
      const SizedBox(height: 28),
      Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: () => context.go('/'),
          borderRadius: BorderRadius.circular(19),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: const LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                colors: [Color(0xFF9BEA68), Color(0xFF39CFA6)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF39CFA6).withValues(alpha: .24),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.home_rounded, color: Color(0xFF10251F), size: 22),
                SizedBox(width: 10),
                Text(
                  'بازگشت به صفحه اصلی',
                  style: TextStyle(
                    color: Color(0xFF10251F),
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(width: 8),
                Icon(Icons.arrow_back_rounded, color: Color(0xFF10251F), size: 19),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
    ]);
  }

  Widget _buildPowerupUsageSummary(Map<String, dynamic> summary) {
    final total = (summary['total_uses'] as num?)?.toInt() ?? 0;
    final items = List<Map<String, dynamic>>.from(summary['items'] ?? const []);
    String titleFor(String key) => switch (key) {
      'remove_two_options' => 'حذف دو گزینه اشتباه',
      'question_hint' => 'راهنمایی',
      'skip_question' => 'عبور از سؤال',
      _ => 'ابزار کمکی',
    };
    IconData iconFor(String key) => switch (key) {
      'remove_two_options' => Icons.filter_2_rounded,
      'question_hint' => Icons.lightbulb_rounded,
      'skip_question' => Icons.skip_next_rounded,
      _ => Icons.bolt_rounded,
    };
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF8F7BFF).withValues(alpha: .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.inventory_2_rounded, color: AppTheme.accent, size: 19),
          const SizedBox(width: 8),
          const Expanded(child: Text('گزارش ابزارهای مصرف‌شده', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
          Text('${_fa(total)} مورد', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 11)),
        ]),
        const SizedBox(height: 10),
        if (items.isEmpty)
          const Text('در این مسابقه از ابزار کمکی استفاده نکردی.', style: TextStyle(color: AppTheme.textMuted, fontSize: 11))
        else
          for (final item in items) ...[
            Builder(builder: (context) {
              final key = item['item_key']?.toString() ?? '';
              final positions = List<dynamic>.from(item['question_positions'] ?? const []);
              final count = (item['usage_count'] as num?)?.toInt() ?? positions.length;
              return Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(iconFor(key), color: AppTheme.accent, size: 17),
                  const SizedBox(width: 8),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(titleFor(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                    const SizedBox(height: 3),
                    Text(
                      positions.isEmpty ? 'تعداد استفاده: ${_fa(count)}' : 'سؤال‌های ${positions.map(_fa).join('، ')}',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
                    ),
                  ])),
                  Text('× ${_fa(count)}', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900)),
                ]),
              );
            }),
          ],
        const SizedBox(height: 7),
        const Text('این گزارش فقط مصرف ابزارهای حساب خودت را نشان می‌دهد.', style: TextStyle(color: AppTheme.textMuted, fontSize: 9)),
      ]),
    );
  }

  Widget _rankingCard(Map<String, dynamic> player) {
    final place = (player['placement'] as num?)?.toInt() ?? 0;
    final isMe = player['user_id'] == _uid;
    return Card(
      child: ListTile(
        leading: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 27, child: CircleAvatar(
            backgroundColor: place == 1
                ? AppTheme.accent.withValues(alpha: .2)
                : AppTheme.primary.withValues(alpha: .2),
            child: Text(_fa(place),
                style: const TextStyle(fontWeight: FontWeight.w900)),
          )),
          const SizedBox(width: 8),
          Container(
            padding: EdgeInsets.all(_teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == null ? 0 : 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: _teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == null
                  ? null
                  : Border.all(
                      color: _teamClanLooks[_clanIdForPlayer(player['user_id'])]?['member_frame_key'] == 'frame_clan_sovereign'
                          ? const Color(0xFFFFD166) : const Color(0xFFB69AFF),
                      width: 2),
            ),
            child: PremiumProfileFrame(
              frameKey: _playerFrames[player['user_id']?.toString()],
              size: 42,
              child: _MatchPlayerAvatar(
                name: player['display_name']?.toString() ?? 'بازیکن',
                avatarPath: player['avatar_path']?.toString(),
                size: 42,
              ),
            ),
          ),
        ]),
        title: ShamsName(
          name: player['display_name']?.toString() ?? 'بازیکن',
          equipped: _playerShams[player['user_id']?.toString()] == true,
          style: TextStyle(fontWeight: FontWeight.bold, color: isMe ? AppTheme.accent : null),
        ),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_fa(player['correct_answers']) + ' پاسخ صحیح',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          if (_teamMatchOverview != null && _clanLabelForPlayer(player['user_id']) != null)
            Text(_clanLabelForPlayer(player['user_id'])!,
              style: const TextStyle(color: Color(0xFFFFD166), fontSize: 9, fontWeight: FontWeight.w900)),
        ]),
        trailing: Text(
          _fa(player['score']),
          style: const TextStyle(
              color: AppTheme.accent,
              fontWeight: FontWeight.w900,
              fontSize: 18),
        ),
      ),
    );
  }

  Widget _resultCard(Map<String,dynamic> r) {
    final correct = r['correct_option'] is Map
      ? Map<String,dynamic>.from(r['correct_option']) : <String,dynamic>{};
    final sources = List<Map<String,dynamic>>.from(r['sources'] ?? const []);
    return Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('سؤال ' + _fa(r['position']),
          style: const TextStyle(color:AppTheme.accent,fontWeight:FontWeight.bold)),
        const SizedBox(height:6),
        Text(r['prompt_fa']?.toString() ?? '',
          style: const TextStyle(fontWeight:FontWeight.bold,height:1.6)),
        const SizedBox(height:8),
        Text('پاسخ صحیح: ' + (correct['text_fa']?.toString() ?? 'نامشخص'),
          style: const TextStyle(color:Color(0xFF35C98A))),
        const SizedBox(height:6),
        Text(r['explanation_fa']?.toString() ?? '',
          style: const TextStyle(color:AppTheme.textMuted,height:1.7)),
        if (sources.isNotEmpty) ...[
          const Divider(height:22),
          const Text('منبع قابل استناد',style:TextStyle(fontWeight:FontWeight.bold)),
          for (final s in sources) Padding(padding: const EdgeInsets.only(top:7),
            child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(s['publisher']?.toString() ?? '',
                style: const TextStyle(color:AppTheme.accent)),
              if ((s['title']?.toString() ?? '').isNotEmpty)
                Text(s['title'].toString(),
                  style: const TextStyle(fontSize:11,color:AppTheme.textMuted,height:1.5)),
              SelectableText(s['url']?.toString() ?? '',
                style: const TextStyle(fontSize:11,color:AppTheme.textMuted)),
            ])),
        ],
      ],
    )));
  }
}
