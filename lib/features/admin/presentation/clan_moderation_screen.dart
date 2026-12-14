import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class ClanModerationScreen extends StatefulWidget {
  const ClanModerationScreen({super.key});
  @override
  State<ClanModerationScreen> createState() => _ClanModerationScreenState();
}

class _ClanModerationScreenState extends State<ClanModerationScreen> {
  final _db = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  String _filter = 'open';
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _reports = [];

  static const _filters = <String, String>{
    'open': 'جدید',
    'reviewing': 'در حال بررسی',
    'resolved': 'رسیدگی‌شده',
    'dismissed': 'ردشده',
    'all': 'همه',
  };
  static const _reasons = <String, String>{
    'spam': 'هرزنامه و تبلیغات',
    'abuse': 'توهین و فحاشی',
    'harassment': 'آزار و مزاحمت',
    'inappropriate_content': 'محتوای نامناسب',
    'hate_speech': 'نفرت‌پراکنی و تبعیض',
    'threats': 'تهدید و ارعاب',
    'other': 'سایر موارد',
  };

  @override
  void initState() { super.initState(); _load(); }

  String _fa(Object? value) {
    const en = '0123456789', fa = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '').split('').map((c) {
      final i = en.indexOf(c); return i < 0 ? c : fa[i];
    }).join();
  }

  String _date(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (d == null) return 'نامشخص';
    return '${_fa(d.year)}/${_fa(d.month.toString().padLeft(2, '0'))}/${_fa(d.day.toString().padLeft(2, '0'))}  ${_fa(d.hour.toString().padLeft(2, '0'))}:${_fa(d.minute.toString().padLeft(2, '0'))}';
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _db.rpc('get_clan_moderation_overview'),
        _db.rpc('get_clan_message_reports', params: {
          'p_status': _filter, 'p_limit': 100, 'p_offset': 0,
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = Map<String, dynamic>.from(results[0] as Map);
        _reports = (results[1] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code == '42501'
            ? 'این حساب دسترسی مدیریت گزارش‌های کلن را ندارد.'
            : 'دریافت گزارش‌ها انجام نشد: ${e.message}';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'ارتباط با سامانه مدیریت برقرار نشد.'; _loading = false; });
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _db.rpc('set_clan_message_report_status', params: {
        'p_report_id': id, 'p_status': status, 'p_notes': '',
      });
      await _load();
    } catch (_) {
      _toast('به‌روزرسانی وضعیت گزارش انجام نشد.');
    }
  }

  Future<void> _suspend(Map<String, dynamic> report) async {
    int? duration = 7;
    final reason = TextEditingController(
      text: 'نقض قوانین گفت‌وگوی کلن: ${_reasons[report['reason']] ?? 'سایر موارد'}',
    );
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: const Row(children: [
            Icon(Icons.gavel_rounded, color: Color(0xFFFF9B72)),
            SizedBox(width: 9),
            Text('محدودسازی حساب کاربر'),
          ]),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('حساب ${report['reported_name'] ?? 'بازیکن'} محدود شود؟ این اقدام دسترسی حساب را مسدود و نشست‌های فعال را باطل می‌کند.',
              style: const TextStyle(height: 1.65, color: AppTheme.textMuted)),
            const SizedBox(height: 14),
            DropdownButtonFormField<int?>(
              value: duration,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'مدت محدودیت'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('۱ روز')),
                DropdownMenuItem(value: 3, child: Text('۳ روز')),
                DropdownMenuItem(value: 7, child: Text('۷ روز')),
                DropdownMenuItem(value: 30, child: Text('۳۰ روز')),
                DropdownMenuItem(value: 365, child: Text('۳۶۵ روز')),
                DropdownMenuItem<int?>(value: null, child: Text('دائم')),
              ],
              onChanged: (value) => refresh(() => duration = value),
            ),
            const SizedBox(height: 12),
            TextField(controller: reason, minLines: 2, maxLines: 4, maxLength: 1000,
              decoration: const InputDecoration(labelText: 'دلیل محدودیت', alignLabelWithHint: true)),
            const SizedBox(height: 5),
            const Text('این اقدام در سوابق مدیریتی ثبت می‌شود.', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB94E4E)),
              onPressed: () {
                if (reason.text.trim().length >= 5) Navigator.pop(dialogContext, true);
              },
              child: const Text('تأیید محدودیت'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      try {
        await _db.rpc('suspend_account_from_clan_report', params: {
          'p_report_id': report['id'],
          'p_duration_days': duration,
          'p_reason': reason.text.trim(),
        });
        _toast(duration == null
            ? 'حساب کاربر به‌صورت دائم مسدود شد.'
            : 'حساب کاربر برای ${_fa(duration)} روز مسدود شد.');
        await _load();
      } on PostgrestException catch (e) {
        _toast('اعمال محدودیت انجام نشد: ${e.message}');
      } catch (_) {
        _toast('اعمال محدودیت انجام نشد.');
      }
    }
    reason.dispose();
  }

  void _toast(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _stat(String title, Object? value, IconData icon, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: .25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(height: 8),
        Text(_fa(value), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        Text(title, style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
      ]),
    ),
  );

  Widget _reportCard(Map<String, dynamic> report) {
    final status = report['status']?.toString() ?? 'open';
    final activeBan = report['active_suspension'] == true;
    final reason = _reasons[report['reason']?.toString()] ?? 'سایر موارد';
    final clan = (report['clan_name'] ?? 'کلن').toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.flag_rounded, color: Color(0xFFFF987B), size: 19),
            const SizedBox(width: 8),
            Expanded(child: Text(reason, style: const TextStyle(fontWeight: FontWeight.w900))),
            _statusChip(status),
          ]),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF202A40),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Colors.white.withValues(alpha: .05)),
            ),
            child: Text(report['message_body']?.toString() ?? '',
              style: const TextStyle(height: 1.8, fontSize: 13)),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 7, runSpacing: 7, children: [
            _meta(Icons.groups_rounded, clan),
            _meta(Icons.person_outline_rounded, 'گزارش‌دهنده: ${report['reporter_name'] ?? 'بازیکن'}'),
            _meta(Icons.person_rounded, 'گزارش‌شده: ${report['reported_name'] ?? 'بازیکن'}'),
          ]),
          if ((report['details']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 9),
            Text('توضیح گزارش‌دهنده: ${report['details']}', style: const TextStyle(color: AppTheme.textMuted, height: 1.6)),
          ],
          const SizedBox(height: 8),
          Text('زمان گزارش: ${_date(report['created_at'])}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
          if (report['decision_notes'] != null) ...[
            const SizedBox(height: 6),
            Text('یادداشت مدیر: ${report['decision_notes']}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ],
          const Divider(height: 22),
          if (status == 'open' || status == 'reviewing') ...[
            Row(children: [
              if (status == 'open')
                Expanded(child: OutlinedButton.icon(
                  onPressed: () => _setStatus(report['id'].toString(), 'reviewing'),
                  icon: const Icon(Icons.visibility_rounded, size: 17),
                  label: const Text('شروع بررسی'),
                )),
              if (status == 'open') const SizedBox(width: 8),
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _setStatus(report['id'].toString(), 'dismissed'),
                icon: const Icon(Icons.close_rounded, size: 17),
                label: const Text('رد گزارش'),
              )),
            ]),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: () => _setStatus(report['id'].toString(), 'resolved'),
              icon: const Icon(Icons.task_alt_rounded, size: 17),
              label: const Text('ثبت رسیدگی و بستن گزارش'),
            )),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: activeBan ? null : () => _suspend(report),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF9D454B)),
              icon: const Icon(Icons.lock_rounded),
              label: Text(activeBan ? 'این حساب محدودیت فعال دارد' : 'محدودسازی حساب کاربر'),
            )),
          ],
        ]),
      ),
    );
  }

  Widget _meta(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .045), borderRadius: BorderRadius.circular(9)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: AppTheme.textMuted),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
    ]),
  );

  Widget _statusChip(String status) {
    final (label, color) = switch (status) {
      'reviewing' => ('در حال بررسی', const Color(0xFFFFC857)),
      'resolved' => ('رسیدگی‌شده', const Color(0xFF5CCB9A)),
      'dismissed' => ('ردشده', const Color(0xFF9BA5B8)),
      _ => ('جدید', const Color(0xFFFF8B72)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('نظارت بر گفت‌وگوی کلن'),
      actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
    ),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('تلاش دوباره')),
          ])))
        : RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(15), children: [
            Row(children: [
              _stat('گزارش جدید', _overview['open_reports'], Icons.flag_rounded, const Color(0xFFFF8B72)),
              const SizedBox(width: 8),
              _stat('در حال بررسی', _overview['reviewing_reports'], Icons.manage_search_rounded, const Color(0xFFFFC857)),
              const SizedBox(width: 8),
              _stat('حساب‌های محدود', _overview['active_suspensions'], Icons.lock_rounded, const Color(0xFFB69AFF)),
            ]),
            const SizedBox(height: 16),
            const Text('گزارش‌های پیام', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _filters.entries.map((entry) => Padding(
                padding: const EdgeInsetsDirectional.only(end: 7),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter == entry.key,
                  onSelected: (_) { setState(() => _filter = entry.key); _load(); },
                ),
              )).toList()),
            ),
            const SizedBox(height: 12),
            if (_reports.isEmpty)
              const Card(child: Padding(
                padding: EdgeInsets.all(25),
                child: Column(children: [
                  Icon(Icons.verified_user_rounded, size: 42, color: AppTheme.accent),
                  SizedBox(height: 10),
                  Text('گزارشی در این بخش وجود ندارد.', style: TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ))
            else ..._reports.map(_reportCard),
          ]),
        ),
  );
}
