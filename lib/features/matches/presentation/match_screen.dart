import 'dart:async';
import 'package:flutter/material.dart';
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
  String get _uid => _client.auth.currentUser!.id;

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
      appBar: AppBar(title: const Text('دوئل دوستانه'),
        actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded))]),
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
                      child: Text('وضعیت مسابقه: ' + status, textAlign: TextAlign.center))),
                  ]),
                ),
    );
  }

  Widget _scoreboard() => Card(child: Padding(
    padding: const EdgeInsets.all(15),
    child: Row(children: [
      for (var i = 0; i < _players.length; i++) ...[
        if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text('VS', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold))),
        Expanded(child: Column(children: [
          CircleAvatar(backgroundColor: AppTheme.primary.withValues(alpha: .2),
            child: Text(_initial(_players[i]['display_name']))),
          const SizedBox(height: 6),
          Text(_players[i]['display_name']?.toString() ?? 'بازیکن',
            maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(_fa(_players[i]['score']), style: const TextStyle(
            color: AppTheme.accent, fontSize: 20, fontWeight: FontWeight.w900)),
          Text(_fa(_players[i]['correct_answers']) + ' پاسخ صحیح',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        ])),
      ],
    ]),
  ));

  Widget _lobby() {
    final ready = _me?['is_ready'] == true;
    final otherReady = _players.any((p) => p['user_id'] != _uid && p['is_ready'] == true);
    return Card(child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
      const Icon(Icons.sports_esports_rounded, size: 44, color: AppTheme.accent),
      const SizedBox(height: 12),
      const Text('اتاق مسابقه آماده است',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text('این دوئل شامل ' + _fa(_data?['question_count']) +
        ' سؤال است. برای هر سؤال ' + _fa(_data?['per_question_seconds']) +
        ' ثانیه فرصت داری.',
        textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textMuted, height: 1.7)),
      const SizedBox(height: 16),
      if (ready)
        Text(otherReady ? 'هر دو بازیکن آماده‌اند؛ مسابقه در حال آغاز است.' :
          'آمادگی تو ثبت شد. منتظر بازیکن دیگر بمان.',
          textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.accent))
      else
        FilledButton.icon(onPressed: _busy ? null : _ready,
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: Text(_busy ? 'در حال ثبت...' : 'من آماده‌ام')),
    ])));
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

  Widget _results() {
    final winner = _data?['winner_user_id']?.toString();
    String? winnerName;
    for (final p in _players) {
      if (p['user_id'] == winner) winnerName = p['display_name']?.toString();
    }
    final results = List<Map<String,dynamic>>.from(_data?['question_results'] ?? const []);
    final title = winner == null ? 'مسابقه مساوی شد' :
      winner == _uid ? 'تو برنده شدی!' : (winnerName ?? 'حریف') + ' برنده شد';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
        const Icon(Icons.emoji_events_rounded,size:48,color:AppTheme.accent),
        const SizedBox(height:10),
        Text(title,style: const TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
        const Text('پاسخ‌ها و منابع علمی مسابقه',
          style: TextStyle(color:AppTheme.textMuted)),
      ]))),
      const SizedBox(height:10),
      for (final r in results) _resultCard(r),
    ]);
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
