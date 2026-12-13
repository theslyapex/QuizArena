import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../../store/presentation/shams_badge.dart';

class ClanAsyncChallengeScreen extends StatefulWidget {
  const ClanAsyncChallengeScreen({super.key, required this.challengeId});
  final String challengeId;
  @override
  State<ClanAsyncChallengeScreen> createState() => _ClanAsyncChallengeScreenState();
}

class _ClanAsyncChallengeScreenState extends State<ClanAsyncChallengeScreen> {
  final _db = Supabase.instance.client;
  Timer? _timer;
  Map<String, dynamic>? _state;
  bool _loading = true, _busy = false;
  String? _error;
  final Map<String, bool> _participantShams = {};
  String _participantSignature = '';

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh(silent: true));
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  Future<void> _refresh({bool silent = false, bool force = false}) async {
    if (!mounted || (_busy && !force)) return;
    try {
      final result = await _db.rpc('get_clan_async_challenge_state',
          params: {'p_challenge_id': widget.challengeId});
      final state = Map<String, dynamic>.from(result as Map);
      final participantIds = (state['participants'] as List? ?? const []).whereType<Map>().map((p) => p['user_id']?.toString() ?? '').where((id) => id.isNotEmpty).toSet().toList()..sort();
      final signature = participantIds.join('|');
      List<MapEntry<String, bool>>? shams;
      if (signature != _participantSignature) {
        shams = await Future.wait(participantIds.map((id) async {
          try { final cosmetics = await _db.rpc('get_public_player_cosmetics', params: {'p_user_id': id}); return MapEntry(id, (cosmetics as Map)['shams_badge_key']?.toString() == 'badge_shams'); }
          catch (_) { return MapEntry<String, bool>(id, false); }
        }));
        _participantSignature = signature;
      }
      if (mounted) setState(() {
        if (shams != null) _participantShams..clear()..addEntries(shams);
        _state = state;
        _loading = false; _error = null;
      });
    } on PostgrestException catch (e) {
      if (mounted && !silent) setState(() {
        _loading = false;
        _error = e.code == '42501'
            ? 'این چالش فقط برای اعضای همان کلن قابل دسترسی است.'
            : 'دریافت وضعیت چالش انجام نشد.';
      });
    } catch (_) {
      if (mounted && !silent) setState(() { _loading = false; _error = 'ارتباط با سرور برقرار نشد.'; });
    }
  }

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _db.rpc('respond_clan_async_challenge', params: {
        'p_challenge_id': widget.challengeId, 'p_accept': accept,
      });
      if (mounted) await _refresh(force: true);
      if (!accept && mounted) Navigator.of(context).maybePop();
    } on PostgrestException catch (e) {
      if (mounted) _toast(e.code == '55000' ? 'مهلت این چالش به پایان رسیده است.' : 'ثبت پاسخ به دعوت انجام نشد.');
    } catch (_) { if (mounted) _toast('ارتباط با سرور برقرار نشد.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _answer(String questionId, String optionId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _db.rpc('submit_clan_async_challenge_answer', params: {
        'p_challenge_id': widget.challengeId,
        'p_question_id': questionId, 'p_option_id': optionId,
      });
      if (mounted) await _refresh(force: true);
    } on PostgrestException catch (e) {
      if (mounted) _toast(e.code == '57014'
          ? 'زمان این سؤال تمام شده است. سؤال بعدی بارگذاری می‌شود.'
          : 'ثبت پاسخ انجام نشد.');
      if (mounted) await _refresh();
    } catch (_) { if (mounted) _toast('ارتباط با سرور برقرار نشد.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _toast(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }
  String _fa(Object? value) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '').split('').map((c) {
      final i = en.indexOf(c); return i < 0 ? c : fa[i];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final q = s?['question'] is Map ? Map<String, dynamic>.from(s!['question'] as Map) : null;
    final attempt = s?['my_attempt'] is Map
        ? Map<String, dynamic>.from(s!['my_attempt'] as Map) : <String, dynamic>{};
    final myStatus = s?['my_status']?.toString() ?? '';
    final participants = s?['participants'] is List
        ? List<Map<String, dynamic>>.from((s!['participants'] as List)
            .whereType<Map>().map((e) => Map<String, dynamic>.from(e)))
        : <Map<String, dynamic>>[];
    final completed = myStatus == 'completed';
    final seconds = (q?['remaining_seconds'] as num?)?.toInt() ?? 0;
    final position = (q?['position'] as num?)?.toInt()
        ?? (attempt['current_position'] as num?)?.toInt() ?? 1;
    final questionCount = (s?['question_count'] as num?)?.toInt() ?? 10;

    return Scaffold(
      appBar: AppBar(title: const Text('چالش غیرهم‌زمان کلن')),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            TextButton(onPressed: _refresh, child: const Text('تلاش دوباره')),
          ]))
        : s == null ? const SizedBox.shrink()
        : RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.all(16), children: [
            _hero(s),
            const SizedBox(height: 16),
            if (myStatus == 'invited') ...[
              const _StatusPanel(icon: Icons.sports_esports_rounded,
                title: 'دعوت به رقابت کلنی',
                subtitle: 'دعوت را بپذیر و هر زمان آماده بودی، نوبت خودت را آغاز کن.'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _busy ? null : () => _respond(true),
                icon: const Icon(Icons.check_circle_rounded), label: const Text('پذیرش و ورود به چالش')),
              OutlinedButton(onPressed: _busy ? null : () => _respond(false), child: const Text('رد دعوت')),
            ] else if (completed) ...[
              const _StatusPanel(icon: Icons.task_alt_rounded, title: 'نوبت تو به پایان رسید',
                subtitle: 'نتیجه و رتبه‌بندی اعضایی که بازی کرده‌اند در جدول زیر نمایش داده می‌شود.'),
              _scoreboard(participants),
            ] else if (myStatus == 'accepted' && q != null) ...[
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('سؤال ' + _fa(position) + ' از ' + _fa(questionCount),
                  style: const TextStyle(fontWeight: FontWeight.w900)),
                Text(_fa(seconds) + ' ثانیه', style: TextStyle(
                  color: seconds <= 5 ? Colors.redAccent : AppTheme.accent,
                  fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 10),
              ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
                value: seconds / ((s['per_question_seconds'] as num?)?.toDouble() ?? 20), minHeight: 7)),
              const SizedBox(height: 22),
              Text(q['prompt_fa']?.toString() ?? '',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, height: 1.8)),
              const SizedBox(height: 15),
              ...(q['options'] as List? ?? const []).map((raw) {
                final option = Map<String, dynamic>.from(raw as Map);
                return Padding(padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(width: double.infinity, child: OutlinedButton(
                    onPressed: _busy || seconds <= 0 ? null
                      : () => _answer(q['id'].toString(), option['id'].toString()),
                    style: OutlinedButton.styleFrom(alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.all(16), side: const BorderSide(color: Color(0xFF465071)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                    child: Text(option['text_fa']?.toString() ?? ''),
                  )));
              }),
              const SizedBox(height: 18),
              _scoreboard(participants),
            ] else ...[
              const _StatusPanel(icon: Icons.hourglass_bottom_rounded, title: 'چالش در دسترس نیست',
                subtitle: 'ممکن است مهلت چالش تمام شده باشد یا دعوت دیگر فعال نباشد.'),
              _scoreboard(participants),
            ],
          ])),
    );
  }

  Widget _hero(Map<String, dynamic> s) => Container(
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xFF49306F), Color(0xFF242342), Color(0xFF17243B)]),
      border: Border.all(color: const Color(0xFFB69AFF).withValues(alpha: .4))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [Icon(Icons.shield_moon_rounded, color: Color(0xFFFFD166), size: 23),
        SizedBox(width: 8), Text('رقابت اختصاصی اعضای کلن',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15))]),
      const SizedBox(height: 10),
      Text(_fa(s['question_count']) + ' سؤال · ' + _fa(s['per_question_seconds']) + ' ثانیه برای هر سؤال',
        style: const TextStyle(color: Color(0xFFE0D6F4), fontSize: 11)),
      const SizedBox(height: 4),
      const Text('هر عضو جداگانه بازی می‌کند و امتیازها در جدول مشترک ثبت می‌شوند.',
        style: TextStyle(color: Color(0xFFB8B8D0), fontSize: 10, height: 1.8)),
    ]),
  );

  Widget _scoreboard(List<Map<String, dynamic>> rows) => Card(
    child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('جدول رقابت کلن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 10),
        for (var i = 0; i < rows.length; i++)
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
            SizedBox(width: 25, child: Text(_fa(i + 1),
              style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900))),
            Expanded(child: ShamsName(name:rows[i]['display_name']?.toString() ?? 'بازیکن',equipped:_participantShams[rows[i]['user_id']?.toString()] == true,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
            Text(rows[i]['status'] == 'completed' ? _fa(rows[i]['score']) + ' امتیاز'
              : rows[i]['status'] == 'accepted' ? 'در حال بازی' : 'در انتظار',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          ])),
      ],
    )),
  );
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: const Color(0xFF20243D),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF9D82D0).withValues(alpha: .3))),
    child: Column(children: [
      Icon(icon, size: 40, color: const Color(0xFFFFD166)),
      const SizedBox(height: 9),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
    ]),
  );
}
