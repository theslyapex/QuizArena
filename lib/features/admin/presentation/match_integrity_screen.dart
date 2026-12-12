import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class MatchIntegrityScreen extends StatefulWidget {
  const MatchIntegrityScreen({super.key});
  @override
  State<MatchIntegrityScreen> createState() => _MatchIntegrityScreenState();
}

class _MatchIntegrityScreenState extends State<MatchIntegrityScreen> {
  final _client = Supabase.instance.client;
  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _items(String key) =>
      ((_data[key] as List?) ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map)).toList();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final result = await _client.rpc('get_match_integrity_overview');
      if (!mounted) return;
      setState(() { _data = Map<String, dynamic>.from(result as Map); _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().contains('42501')
            ? 'این حساب دسترسی مدیریت تخلفات را ندارد.'
            : 'دریافت اطلاعات مدیریت انجام نشد.';
        _loading = false;
      });
    }
  }

  String _short(Object? value) {
    final raw = value?.toString() ?? '';
    return raw.length > 12 ? raw.substring(0, 8) + '…' : raw;
  }

  String _eventLabel(String? value) => switch (value) {
    'repeat_opponent_pair' => 'تکرار مسابقه با یک حریف',
    'possible_result_farming' => 'احتمال تبانی در نتیجه',
    'unusually_fast_answers' => 'پاسخ‌های صحیح بسیار سریع',
    'repeated_timeouts' => 'پاسخ‌ندادن مکرر',
    'disconnect_or_exit_gap' => 'وقفه طولانی در اتصال مسابقه',
    _ => 'رفتار غیرعادی',
  };

  String _reasonLabel(String? value) => switch (value) {
    'cheating' => 'تقلب یا تبانی',
    'abuse' => 'رفتار توهین‌آمیز',
    'spam' => 'هرزنامه',
    'inappropriate_content' => 'محتوای نامناسب',
    _ => 'سایر موارد',
  };

  Future<void> _reviewEvent(Map<String, dynamic> event, String status) async {
    try {
      await _client.rpc('review_match_integrity_event', params: {
        'p_event_id': event['id'], 'p_status': status,
        'p_notes': status == 'dismissed' ? 'پس از بررسی، تخلف تأیید نشد.' : '',
      });
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ثبت نتیجه بررسی انجام نشد.')));
    }
  }

  Future<void> _reviewReport(Map<String, dynamic> report, String status) async {
    try {
      await _client.rpc('review_match_report', params: {
        'p_report_id': report['id'], 'p_status': status,
      });
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('به‌روزرسانی گزارش انجام نشد.')));
    }
  }


  Future<void> _reviewAppeal(Map<String, dynamic> appeal, String status) async {
    final notes = TextEditingController(
      text: status == 'accepted'
          ? 'درخواست تجدیدنظر پذیرفته شد و محدودیت رتبه‌دار لغو شد.'
          : status == 'rejected'
              ? 'پس از بررسی، دلایل ارائه‌شده برای لغو محدودیت کافی تشخیص داده نشد.'
              : '',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(status == 'accepted'
            ? 'پذیرش اعتراض'
            : status == 'rejected'
                ? 'رد اعتراض'
                : 'ارجاع برای بررسی'),
        content: TextField(
          controller: notes,
          maxLength: 2000,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'یادداشت تصمیم مدیر',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ثبت تصمیم'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      notes.dispose();
      return;
    }
    try {
      await _client.rpc('review_player_match_appeal', params: {
        'p_appeal_id': appeal['id'],
        'p_status': status,
        'p_decision_notes': notes.text.trim(),
      });
      notes.dispose();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(status == 'accepted'
              ? 'اعتراض پذیرفته شد و محدودیت لغو شد.'
              : status == 'rejected'
                  ? 'اعتراض رد شد.'
                  : 'درخواست به وضعیت بررسی منتقل شد.'),
        ));
      }
    } catch (_) {
      notes.dispose();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ثبت تصمیم درباره اعتراض انجام نشد.')),
      );
    }
  }

  Future<void> _restrictPlayer(String? userId) async {
    if (userId == null || userId.isEmpty) return;
    final hours = TextEditingController(text: '24');
    final reason = TextEditingController(text: 'تخلف تأییدشده در مسابقات رتبه‌دار');
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('محدودیت مسابقات رتبه‌دار'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: hours, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'مدت محدودیت به ساعت (۱ تا ۷۲۰)')),
          const SizedBox(height: 10),
          TextField(controller: reason, maxLines: 3,
            decoration: const InputDecoration(labelText: 'دلیل ثبت محدودیت')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('اعمال محدودیت')),
        ],
      ),
    );
    if (result != true) { hours.dispose(); reason.dispose(); return; }
    final duration = int.tryParse(hours.text.trim());
    if (duration == null || duration < 1 || duration > 720 || reason.text.trim().length < 5) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مدت یا دلیل محدودیت معتبر نیست.')));
      hours.dispose(); reason.dispose(); return;
    }
    try {
      await _client.rpc('set_player_match_restriction', params: {
        'p_user_id': userId, 'p_duration_hours': duration, 'p_reason': reason.text.trim(),
      });
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('محدودیت مسابقات رتبه‌دار اعمال شد.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اعمال محدودیت انجام نشد.')));
    } finally { hours.dispose(); reason.dispose(); }
  }

  Future<void> _revokeRestriction(String id) async {
    try {
      await _client.rpc('revoke_player_match_restriction', params: {'p_restriction_id': id});
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لغو محدودیت انجام نشد.')));
    }
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(bottom: 9),
        child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      if (children.isEmpty)
        const Card(child: Padding(padding: EdgeInsets.all(16),
          child: Text('موردی برای نمایش وجود ندارد.', style: TextStyle(color: AppTheme.textMuted))))
      else ...children,
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final events = _items('events');
    final reports = _items('reports');
    final restrictions = _items('restrictions');
    final appeals = _items('appeals');
    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت سلامت رقابت'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.shield_outlined, size: 44, color: AppTheme.textMuted),
                    const SizedBox(height: 12), Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('تلاش دوباره')),
                  ])))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Row(children: [
                      _stat('هشدارها', events.length),
                      _stat('گزارش‌ها', reports.length),
                      _stat('محدودیت فعال', restrictions.length),
                    ]),
                    const SizedBox(height: 18),
                    _section('هشدارهای خودکار', events.map((event) => Card(
                      margin: const EdgeInsets.only(bottom: 9),
                      child: Padding(padding: const EdgeInsets.all(14), child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(_eventLabel(event['event_type']?.toString()),
                              style: const TextStyle(fontWeight: FontWeight.bold))),
                            Text(event['severity']?.toString() ?? '',
                              style: TextStyle(color: event['severity'] == 'high' ? Colors.redAccent : AppTheme.accent)),
                          ]),
                          const SizedBox(height: 7),
                          Text('بازیکن: ' + _short(event['subject_user_id']) + '  •  مسابقه: ' + _short(event['match_id']),
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                          if (event['evidence'] != null) ...[
                            const SizedBox(height: 7),
                            Text('شواهد: ' + event['evidence'].toString(),
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.5)),
                          ],
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            OutlinedButton(onPressed: () => _reviewEvent(event, 'reviewing'), child: const Text('در حال بررسی')),
                            FilledButton.tonal(onPressed: () => _reviewEvent(event, 'confirmed'), child: const Text('تأیید تخلف')),
                            OutlinedButton(onPressed: () => _reviewEvent(event, 'dismissed'), child: const Text('رد هشدار')),
                            if (event['subject_user_id'] != null)
                              FilledButton.tonal(onPressed: () => _restrictPlayer(event['subject_user_id']?.toString()),
                                child: const Text('محدودیت رتبه‌دار')),
                          ]),
                        ],
                      )),
                    )).toList()),
                    _section('گزارش‌های بازیکنان', reports.map((report) => Card(
                      margin: const EdgeInsets.only(bottom: 9),
                      child: Padding(padding: const EdgeInsets.all(14), child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_reasonLabel(report['reason']?.toString()),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Text('گزارش‌دهنده: ' + _short(report['reporter_id']) + '  •  گزارش‌شده: ' + _short(report['reported_user_id']) + '  •  مسابقه: ' + _short(report['match_id']),
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                          if ((report['details']?.toString() ?? '').isNotEmpty) ...[
                            const SizedBox(height: 8), Text(report['details'].toString()),
                          ],
                          const SizedBox(height: 10),
                          Wrap(spacing: 8, children: [
                            OutlinedButton(onPressed: () => _reviewReport(report, 'reviewing'), child: const Text('در حال بررسی')),
                            FilledButton.tonal(onPressed: () => _reviewReport(report, 'resolved'), child: const Text('رسیدگی شد')),
                            OutlinedButton(onPressed: () => _reviewReport(report, 'dismissed'), child: const Text('رد گزارش')),
                            if (report['reported_user_id'] != null)
                              FilledButton.tonal(onPressed: () => _restrictPlayer(report['reported_user_id']?.toString()),
                                child: const Text('محدودیت رتبه‌دار')),
                          ]),
                        ],
                      )),
                    )).toList()),
                    _section('درخواست‌های تجدیدنظر', appeals.map((appeal) => Card(
                      margin: const EdgeInsets.only(bottom: 9),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('درخواست بازیکن برای بازبینی محدودیت',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 7),
                            Text('بازیکن: ' + _short(appeal['user_id']) +
                                '  •  محدودیت: ' + _short(appeal['restriction_id']),
                                style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                            const SizedBox(height: 10),
                            const Text('دلیل اعتراض', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text(appeal['reason']?.toString() ?? '', style: const TextStyle(height: 1.5)),
                            if ((appeal['evidence']?.toString() ?? '').isNotEmpty) ...[
                              const SizedBox(height: 9),
                              const Text('مدارک تکمیلی', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text(appeal['evidence'].toString(), style: const TextStyle(height: 1.5)),
                            ],
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              OutlinedButton(
                                onPressed: () => _reviewAppeal(appeal, 'reviewing'),
                                child: const Text('در حال بررسی'),
                              ),
                              FilledButton.tonal(
                                onPressed: () => _reviewAppeal(appeal, 'accepted'),
                                child: const Text('پذیرش و لغو محدودیت'),
                              ),
                              OutlinedButton(
                                onPressed: () => _reviewAppeal(appeal, 'rejected'),
                                child: const Text('رد اعتراض'),
                              ),
                            ]),
                          ],
                        ),
                      ),
                    )).toList()),
                    _section('محدودیت‌های فعال', restrictions.map((item) => Card(
                      margin: const EdgeInsets.only(bottom: 9),
                      child: ListTile(
                        title: Text('بازیکن ' + _short(item['user_id'])),
                        subtitle: Text(item['reason']?.toString() ?? ''),
                        trailing: IconButton(tooltip: 'لغو محدودیت',
                          onPressed: () => _revokeRestriction(item['id'].toString()),
                          icon: const Icon(Icons.lock_open_rounded)),
                      ),
                    )).toList()),
                  ]),
                ),
    );
  }

  Widget _stat(String label, int value) => Expanded(child: Card(
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(children: [
        Text(value.toString(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.accent)),
        const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
      ]),
    ),
  ));
}
