import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.matchId});
  final String matchId;
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  final _client = Supabase.instance.client;
  Timer? _timer;
  Map<String, dynamic>? _data;
  bool _loading = true, _busy = false, _refreshing = false;
  String? _error;
  Duration _serverOffset = Duration.zero;
  DateTime? _lastPresencePing;
  String get _uid => _client.auth.currentUser!.id;
  bool get _isBattle => _data?['mode'] == 'battle';

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final result = await _client.rpc('get_match_state',
          params: {'p_match_id': widget.matchId});
      final value = Map<String, dynamic>.from(result as Map);
      final matchStatus = value['status']?.toString();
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
      if (mounted) setState(() { _data = value; _loading = false; _error = null; });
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

  String _initial(Object? value) {
    final name = value?.toString() ?? '';
    return name.isEmpty ? '؟' : name.substring(0, 1);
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
              : () => Navigator.of(context).maybePop(),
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
                    CircleAvatar(
                      radius: columns == 4 ? 17 : 21,
                      backgroundColor: AppTheme.primary.withValues(alpha: .3),
                      child: Text(_initial(player['display_name'])),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      player['display_name']?.toString() ?? 'بازیکن',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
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

  Widget _lobby() {
    final ready = _me?['is_ready'] == true;
    final readyCount = _players.where((p) => p['is_ready'] == true).length;
    final maxPlayers = (_data?['max_players'] as num?)?.toInt() ?? 2;
    final enoughPlayers = !_isBattle || _players.length >= 3;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(_isBattle ? Icons.groups_rounded : Icons.sports_esports_rounded,
                size: 44, color: AppTheme.accent),
            const SizedBox(height: 12),
            Text(
              _isBattle ? 'لابی نبرد گروهی' : 'اتاق مسابقه آماده است',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _isBattle
                  ? 'برای شروع، حداقل سه بازیکن باید وارد اتاق شوند و همه آمادگی خود را ثبت کنند.'
                  : 'این دوئل شامل ' + _fa(_data?['question_count']) +
                      ' سؤال است. برای هر سؤال ' +
                      _fa(_data?['per_question_seconds']) + ' ثانیه فرصت داری.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted, height: 1.7),
            ),
            if (_isBattle) ...[
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Text('کد ورود دوستان',
                        style: TextStyle(color: AppTheme.textMuted)),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SelectableText(
                          _data?['room_code']?.toString() ?? '------',
                          style: const TextStyle(
                            fontSize: 27,
                            letterSpacing: 5,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.accent,
                          ),
                        ),
                        IconButton(
                          tooltip: 'کپی کد اتاق',
                          onPressed: _copyRoomCode,
                          icon: const Icon(Icons.copy_rounded),
                        ),
                      ],
                    ),
                    Text(
                      _fa(_players.length) + ' از ' + _fa(maxPlayers) + ' بازیکن',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _fa(readyCount) + ' از ' + _fa(_players.length) + ' نفر آماده‌اند',
                      style: const TextStyle(color: AppTheme.accent),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (!enoughPlayers)
              const Text(
                'برای فعال شدن دکمه آمادگی، حداقل سه بازیکن وارد اتاق شوند.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted),
              )
            else if (ready)
              Text(
                readyCount == _players.length
                    ? 'همه آماده‌اند؛ مسابقه در حال آغاز است.'
                    : 'آمادگی تو ثبت شد. منتظر بقیه بازیکنان بمان.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.accent),
              )
            else
              FilledButton.icon(
                onPressed: _busy ? null : _ready,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: Text(_busy ? 'در حال ثبت...' : 'من آماده‌ام'),
                style: _isBattle
                    ? FilledButton.styleFrom(backgroundColor: const Color(0xFF168D76))
                    : null,
              ),
          ],
        ),
      ),
    );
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

  Widget _question() {
    final raw = _data?['current_question'];
    if (raw is! Map) return const Card(child: Padding(
      padding: EdgeInsets.all(20), child: Text('در حال دریافت سؤال بعدی...')));
    final q = Map<String,dynamic>.from(raw);
    final opts = List<Map<String,dynamic>>.from(q['options'] ?? const []);
    final answered = q['has_answered'] == true;
    final left = (q['seconds_remaining'] as num?)?.toInt() ?? 0;
    final total = (_data?['per_question_seconds'] as num?)?.toInt() ?? 15;
    final progress = (left / total).clamp(0.0,1.0).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('سؤال ' + _fa(q['position']) + ' از ' + _fa(_data?['question_count']),
          style: const TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.bold)),
        Text(_fa(left) + ' ثانیه', style: const TextStyle(color: AppTheme.accent)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
        value: progress, minHeight: 7, color: left <= 5 ? Colors.redAccent : AppTheme.accent)),
      const SizedBox(height: 16),
      Card(child: Padding(padding: const EdgeInsets.all(20), child: Text(
        q['prompt_fa']?.toString() ?? '', textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 18, height: 1.8, fontWeight: FontWeight.bold)))),
      const SizedBox(height: 10),
      for (final o in opts)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton(
          onPressed: answered || _busy || left <= 0 ? null :
            () => _answer(q['id'].toString(),o['id'].toString()),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 15,vertical: 15),
            alignment: Alignment.centerRight,
            side: const BorderSide(color: Color(0xFF35415F))),
          child: Row(children: [
            CircleAvatar(radius: 13, backgroundColor: AppTheme.primary.withValues(alpha:.2),
              child: Text(_fa(o['option_key']),style: const TextStyle(fontSize: 11))),
            const SizedBox(width: 10),
            Expanded(child: Text(o['text_fa']?.toString() ?? '')),
          ]),
        )),
      if (answered) const Padding(padding: EdgeInsets.all(10), child: Text(
        'پاسخ تو ثبت شد. منتظر سؤال بعدی بمان.', textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.accent))),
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
      if (player['user_id'] == winner) {
        winnerName = player['display_name']?.toString();
      }
    }
    final results =
        List<Map<String, dynamic>>.from(_data?['question_results'] ?? const []);
    final title = winner == null
        ? 'رقابت مساوی شد'
        : winner == _uid
            ? 'تو قهرمان شدی!'
            : (winnerName ?? 'بازیکن برتر') + ' قهرمان شد';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                const Icon(Icons.emoji_events_rounded,
                    size: 48, color: AppTheme.accent),
                const SizedBox(height: 10),
                Text(
                  _isBattle ? 'پایان نبرد گروهی' : title,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                if (_isBattle)
                  Text(title, style: const TextStyle(color: AppTheme.accent)),
                const Text('جدول نهایی رتبه‌بندی',
                    style: TextStyle(color: AppTheme.textMuted)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (final player in _rankedPlayers) ...[
          _rankingCard(player),
          if (player['user_id'] != _uid)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => _reportMatchPlayer(player),
                icon: const Icon(Icons.flag_outlined, size: 17),
                label: const Text('گزارش این بازیکن'),
              ),
            ),
        ],
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('پاسخ‌ها و منابع علمی مسابقه',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        for (final result in results) _resultCard(result),
      ],
    );
  }

  Widget _rankingCard(Map<String, dynamic> player) {
    final place = (player['placement'] as num?)?.toInt() ?? 0;
    final isMe = player['user_id'] == _uid;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: place == 1
              ? AppTheme.accent.withValues(alpha: .2)
              : AppTheme.primary.withValues(alpha: .2),
          child: Text(_fa(place),
              style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        title: Text(
          player['display_name']?.toString() ?? 'بازیکن',
          style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isMe ? AppTheme.accent : null),
        ),
        subtitle: Text(
          _fa(player['correct_answers']) + ' پاسخ صحیح',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
        ),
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
