import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class DisciplineScreen extends StatefulWidget {
  const DisciplineScreen({super.key});

  @override
  State<DisciplineScreen> createState() => _DisciplineScreenState();
}

class _DisciplineScreenState extends State<DisciplineScreen> {
  final _client = Supabase.instance.client;
  List<Map<String, dynamic>> _restrictions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fa(Object? value) {
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '').split('').map((char) {
      final i = latin.indexOf(char);
      return i < 0 ? char : persian[i];
    }).join();
  }

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'نامشخص';
    return '${_fa(date.year)}/${_fa(date.month.toString().padLeft(2, '0'))}/${_fa(date.day.toString().padLeft(2, '0'))}  ${_fa(date.hour.toString().padLeft(2, '0'))}:${_fa(date.minute.toString().padLeft(2, '0'))}';
  }

  bool _active(Map<String, dynamic> item) {
    final end = DateTime.tryParse(item['ends_at']?.toString() ?? '');
    return item['revoked_at'] == null && end != null && end.isAfter(DateTime.now());
  }

  String _appealStatus(String? status) => switch (status) {
    'pending' => 'در انتظار بررسی',
    'reviewing' => 'در حال بررسی',
    'accepted' => 'اعتراض پذیرفته شد',
    'rejected' => 'اعتراض رد شد',
    _ => 'ثبت نشده',
  };

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final result = await _client.rpc('get_my_match_discipline');
      if (!mounted) return;
      final data = Map<String, dynamic>.from(result as Map);
      setState(() {
        _restrictions = ((data['restrictions'] as List?) ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map)).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'دریافت سوابق انضباطی انجام نشد.'; _loading = false; });
    }
  }

  Future<void> _submitAppeal(Map<String, dynamic> item) async {
    final reason = TextEditingController();
    final evidence = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ثبت درخواست تجدیدنظر'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('دلیل خود برای اعتراض را دقیق توضیح بده. درخواست‌ها توسط مدیر بررسی می‌شوند.'),
              const SizedBox(height: 12),
              TextFormField(
                controller: reason,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'دلیل اعتراض', alignLabelWithHint: true),
                validator: (value) => (value?.trim().length ?? 0) < 20
                    ? 'حداقل ۲۰ نویسه توضیح لازم است.' : null,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: evidence,
                minLines: 2,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(labelText: 'مدارک و توضیحات تکمیلی (اختیاری)', alignLabelWithHint: true),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('انصراف')),
          FilledButton(onPressed: () {
            if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true);
          }, child: const Text('ارسال درخواست')),
        ],
      ),
    );
    if (accepted != true || !mounted) {
      reason.dispose();
      evidence.dispose();
      return;
    }
    try {
      await _client.rpc('submit_match_restriction_appeal', params: {
        'p_restriction_id': item['id'],
        'p_reason': reason.text.trim(),
        'p_evidence': evidence.text.trim(),
      });
      reason.dispose();
      evidence.dispose();
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('درخواست تجدیدنظر ثبت شد.')),
      );
    } on PostgrestException catch (error) {
      reason.dispose();
      evidence.dispose();
      final message = error.code == '23505'
          ? 'برای این محدودیت قبلاً درخواست ثبت کرده‌ای.'
          : 'ثبت درخواست انجام نشد. دوباره تلاش کن.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      reason.dispose();
      evidence.dispose();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با سرور برقرار نشد.')),
      );
    }
  }

  Widget _restrictionCard(Map<String, dynamic> item) {
    final active = _active(item);
    final appealId = item['appeal_id'];
    final appealStatus = item['appeal_status']?.toString();
    final finalDecision = appealStatus == 'accepted' || appealStatus == 'rejected';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(active ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: active ? Colors.orangeAccent : AppTheme.accent),
            const SizedBox(width: 8),
            Expanded(child: Text(active ? 'محدودیت فعال مسابقات رتبه‌دار' : 'سابقه محدودیت',
                style: const TextStyle(fontWeight: FontWeight.bold))),
            Text(active ? 'فعال' : (item['revoked_at'] != null ? 'لغوشده' : 'پایان‌یافته'),
                style: TextStyle(color: active ? Colors.orangeAccent : AppTheme.textMuted)),
          ]),
          const SizedBox(height: 12),
          Text(item['reason']?.toString() ?? '', style: const TextStyle(height: 1.6)),
          const SizedBox(height: 10),
          Text('شروع: ${_date(item['starts_at'])}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
          const SizedBox(height: 4),
          Text('پایان: ${_date(item['ends_at'])}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
          if (appealId != null) ...[
            const Divider(height: 24),
            Row(children: [
              const Icon(Icons.gavel_rounded, size: 18, color: AppTheme.accent),
              const SizedBox(width: 7),
              Expanded(child: Text(_appealStatus(appealStatus),
                  style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
            if ((item['decision_notes']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 7),
              Text('توضیح مدیر: ${item['decision_notes']}',
                  style: const TextStyle(color: AppTheme.textMuted, height: 1.5)),
            ],
            if (appealStatus == 'pending' || appealStatus == 'reviewing')
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Text('درخواست تو در صف رسیدگی قرار دارد.',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              ),
          ] else if (active) ...[
            const Divider(height: 24),
            FilledButton.icon(
              onPressed: () => _submitAppeal(item),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('درخواست تجدیدنظر'),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text('برای هر محدودیت فقط یک درخواست تجدیدنظر قابل ثبت است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('سوابق انضباطی و اعتراض'),
      actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _load, child: const Text('تلاش دوباره')),
                ]),
              ))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Icon(Icons.info_outline_rounded, color: AppTheme.accent),
                          const SizedBox(width: 10),
                          Expanded(child: Text(
                            'محدودیت‌های این بخش فقط مسابقات رتبه‌دار را تحت تأثیر قرار می‌دهند. مسابقات دوستانه و اتاق‌های خصوصی همچنان در دسترس هستند. درخواست تجدیدنظر توسط مدیر بررسی می‌شود.',
                            style: const TextStyle(height: 1.6),
                          )),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_restrictions.isEmpty)
                      const Card(child: Padding(
                        padding: EdgeInsets.all(22),
                        child: Column(children: [
                          Icon(Icons.verified_user_outlined, size: 42, color: AppTheme.accent),
                          SizedBox(height: 10),
                          Text('سابقه محدودیت انضباطی ثبت نشده است.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.bold)),
                        ]),
                      ))
                    else ..._restrictions.map(_restrictionCard),
                  ],
                ),
              ),
  );
}
