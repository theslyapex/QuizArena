import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';

class QuestionAdminScreen extends StatefulWidget {
  const QuestionAdminScreen({super.key});
  @override
  State<QuestionAdminScreen> createState() => _QuestionAdminScreenState();
}

class _QuestionAdminScreenState extends State<QuestionAdminScreen> {
  final client = Supabase.instance.client;
  Map<String, dynamic>? data;
  bool loading = true;
  String? error;
  String filter = 'all';
  int offset = 0;
  int totalCount = 0;
  Map<String, dynamic> counts = const {};
  final Set<String> selectedIds = <String>{};
  bool selectingAll = false;
  bool bulkWorking = false;
  static const int pageSize = 50;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await client.rpc('get_question_admin_page', params: {
        'p_status': filter,
        'p_limit': pageSize,
        'p_offset': offset,
      });
      if (!mounted) return;
      final page = Map<String, dynamic>.from(result as Map);
      setState(() {
        data = page;
        totalCount = (page['total_count'] as num?)?.toInt() ?? 0;
        counts = Map<String, dynamic>.from(page['counts'] as Map? ?? const {});
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString().contains('42501') || e.toString().toLowerCase().contains('administrator')
            ? 'این حساب دسترسی مدیریت بانک سؤال را ندارد.'
            : 'دریافت اطلاعات انجام نشد. اتصال سرور را بررسی کن.';
        loading = false;
      });
    }
  }

  List<Map<String, dynamic>> items(String key) =>
      ((data?[key] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  bool get allVisibleSelected => items('questions').isNotEmpty &&
      items('questions').every((q) => selectedIds.contains(q['id'].toString()));

  Future<void> selectAllMatching() async {
    if (selectingAll || totalCount == 0) return;
    setState(() => selectingAll = true);
    try {
      final ids = <String>{};
      for (var start = 0; start < totalCount; start += 100) {
        final result = await client.rpc('get_question_admin_page', params: {
          'p_status': filter, 'p_limit': 100, 'p_offset': start,
        });
        final page = Map<String, dynamic>.from(result as Map);
        final questions = (page['questions'] as List? ?? const []);
        ids.addAll(questions.map((q) => (q as Map)['id'].toString()));
      }
      if (!mounted) return;
      setState(() { selectedIds..clear()..addAll(ids); selectingAll = false; });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${ids.length} سؤال از فیلتر فعلی انتخاب شد.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => selectingAll = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('انتخاب همه سؤال‌ها انجام نشد: $e')));
    }
  }

  Future<void> bulkChangeStatus(String targetStatus) async {
    if (selectedIds.isEmpty || bulkWorking) return;
    final ids = <String>[];
    for (var start = 0; start < totalCount; start += 100) {
      final result = await client.rpc('get_question_admin_page', params: {
        'p_status': filter, 'p_limit': 100, 'p_offset': start,
      });
      final page = Map<String, dynamic>.from(result as Map);
      for (final raw in (page['questions'] as List? ?? const [])) {
        final q = Map<String, dynamic>.from(raw as Map);
        final id = q['id'].toString();
        final status = q['status']?.toString();
        final eligible = targetStatus == 'review'
            ? status == 'draft'
            : targetStatus == 'published'
                ? status == 'draft' || status == 'review'
                : false;
        if (selectedIds.contains(id) && eligible) ids.add(id);
      }
    }
    if (ids.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سؤال واجد شرایطی برای این عملیات انتخاب نشده است.')));
      return;
    }
    setState(() => bulkWorking = true);
    var succeeded = 0;
    final failures = <({String id, String reason})>[];
    // Process in bounded parallel batches so selecting thousands of questions
    // does not require thousands of sequential network round-trips.
    for (var start = 0; start < ids.length; start += 25) {
      final batch = ids.skip(start).take(25);
      final results = await Future.wait(batch.map((id) async {
        try {
          await client.rpc('set_question_admin_status', params: {
            'p_question_id': id, 'p_status': targetStatus, 'p_review_notes': null,
          });
          return (id: id, ok: true, reason: '');
        } catch (error) {
          final reason = error is PostgrestException ? error.message : error.toString();
          return (id: id, ok: false, reason: reason);
        }
      }));
      for (final result in results) {
        if (result.ok) {
          succeeded++;
        } else {
          failures.add((id: result.id, reason: result.reason));
        }
      }
    }
    if (!mounted) return;
    setState(() { bulkWorking = false; selectedIds.removeAll(ids); });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      '$succeeded سؤال با موفقیت ${targetStatus == 'review' ? 'به بازبینی ارسال شد' : 'منتشر شد'}${failures.isEmpty ? '.' : '، ${failures.length} مورد ناموفق بود.'}',
    )));
    await load();
    if (failures.isNotEmpty && mounted) {
      final reasonCounts = <String, int>{};
      for (final failure in failures) {
        reasonCounts.update(failure.reason, (count) => count + 1, ifAbsent: () => 1);
      }
      final reasons = reasonCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('علت ناموفق بودن انتشار'),
          content: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${failures.length} سؤال منتشر نشد. جزئیات خطا از سرور:'),
              const SizedBox(height: 12),
              for (final entry in reasons.take(4)) Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text('• ${entry.value} مورد: ${entry.key}', style: const TextStyle(height: 1.6)),
              ),
            ],
          )),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('متوجه شدم'))],
        ),
      );
    }
  }

  Future<void> edit([Map<String, dynamic>? question]) async {
    final isPublished = question?['status'] == 'published';
    if (isPublished) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ویرایش سؤال منتشرشده'),
          content: const Text(
            'با ذخیره تغییرات، یک نسخه جدید و منتشرشده ساخته می‌شود. نسخه قبلی و محتوای آن برای حفظ سوابق مسابقات گذشته دست‌نخورده باقی می‌ماند.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ادامه ویرایش')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => QuestionEditor(categories: items('categories'), sources: items('sources'), question: question),
    ));
    if (saved == true) load();
  }

  Future<void> changeStatus(Map<String, dynamic> q, String status) async {
    try {
      await client.rpc('set_question_admin_status', params: {
        'p_question_id': q['id'], 'p_status': status, 'p_review_notes': null,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status == 'review' ? 'سؤال به صف بازبینی رفت.' : 'سؤال منتشر شد.')));
      load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('عملیات انجام نشد: ' + e.toString())));
    }
  }

  String statusLabel(String s) => switch (s) {
    'draft' => 'پیش‌نویس', 'review' => 'در انتظار بازبینی',
    'published' => 'منتشرشده', 'retired' => 'بایگانی‌شده', _ => s,
  };

  @override
  Widget build(BuildContext context) {
    final shown = items('questions');
    int countFor(String key) => (counts[key] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('مدیریت بانک سؤال'),
        actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh_rounded))]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: data == null ? null : () => edit(),
        icon: const Icon(Icons.add_rounded), label: const Text('سؤال جدید')),
      body: loading ? const Center(child: CircularProgressIndicator())
        : error != null ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline_rounded, size: 42, color: AppTheme.textMuted),
              const SizedBox(height: 12), Text(error!, textAlign: TextAlign.center),
              const SizedBox(height: 12), OutlinedButton(onPressed: load, child: const Text('تلاش دوباره')),
            ])))
        : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
            Row(children: [
              stat('کل', countFor('all'), AppTheme.textPrimary),
              stat('پیش‌نویس', countFor('draft'), AppTheme.textMuted),
              stat('بازبینی', countFor('review'), AppTheme.accent),
              stat('منتشر', countFor('published'), const Color(0xFF49C99A)),
            ]),
            const SizedBox(height: 18),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('همه')),
                ButtonSegment(value: 'draft', label: Text('پیش‌نویس')),
                ButtonSegment(value: 'review', label: Text('بازبینی')),
                ButtonSegment(value: 'published', label: Text('منتشر')),
              ],
              selected: {filter}, showSelectedIcon: false,
              onSelectionChanged: (v) {
                setState(() { filter = v.first; offset = 0; selectedIds.clear(); });
                load();
              }),
            const SizedBox(height: 12),
            if (shown.isNotEmpty) ...[
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF27314D))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Checkbox(value: allVisibleSelected, onChanged: bulkWorking ? null : (v) => setState(() {
                      if (v == true) { selectedIds.addAll(shown.map((q) => q['id'].toString())); }
                      else { selectedIds.removeAll(shown.map((q) => q['id'].toString())); }
                    })),
                    const Expanded(child: Text('انتخاب همه سؤال‌های این صفحه')),
                    Text('${selectedIds.length} انتخاب', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold)),
                  ]),
                  TextButton.icon(onPressed: selectingAll || bulkWorking ? null : selectAllMatching,
                    icon: selectingAll ? const SizedBox(width: 16,height: 16,child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.select_all_rounded),
                    label: Text(selectingAll ? 'در حال انتخاب همه...' : 'انتخاب تمام ${countFor(filter)} سؤال در این فیلتر')),
                  if (selectedIds.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [
                    if (filter == 'all' || filter == 'draft') FilledButton.tonalIcon(
                      onPressed: bulkWorking ? null : () => bulkChangeStatus('review'),
                      icon: const Icon(Icons.fact_check_outlined), label: const Text('ارسال انتخاب‌شده‌ها به بازبینی')),
                    if (filter == 'all' || filter == 'draft' || filter == 'review') FilledButton.icon(
                      onPressed: bulkWorking ? null : () => bulkChangeStatus('published'),
                      icon: const Icon(Icons.publish_rounded), label: const Text('انتشار انتخاب‌شده‌ها (پیش‌نویس و بازبینی)')),
                    TextButton(onPressed: bulkWorking ? null : () => setState(selectedIds.clear), child: const Text('لغو انتخاب')),
                  ]),
                  if (bulkWorking) const LinearProgressIndicator(),
                ])),
              const SizedBox(height: 12),
            ],
            if (shown.isEmpty) const Padding(padding: EdgeInsets.all(35), child: Center(child: Text('سؤالی در این بخش وجود ندارد.'))),
            ...shown.map((q) {
              final s = q['status'].toString();
              final color = s == 'published' ? const Color(0xFF49C99A) : s == 'review' ? AppTheme.accent : AppTheme.textMuted;
              return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(
                padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Checkbox(value: selectedIds.contains(q['id'].toString()), onChanged: bulkWorking ? null : (v) => setState(() {
                      if (v == true) selectedIds.add(q['id'].toString()); else selectedIds.remove(q['id'].toString());
                    })),
                    Expanded(child: Text(q['category_title']?.toString() ?? 'بدون دسته', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11))),
                    Text(statusLabel(s), style: TextStyle(color: color, fontSize: 11)),
                  ]),
                  const SizedBox(height: 9),
                  Text(q['prompt_fa']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600, height: 1.7)),
                  const SizedBox(height: 8),
                  Text('دشواری: ' + (q['difficulty']?.toString() ?? '-') + '  •  نسخه ' + (q['content_version']?.toString() ?? '۱'),
                    style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  if (s != 'retired') ...[
                    const Divider(height: 20),
                    Wrap(spacing: 6, children: [
                      TextButton.icon(
                        onPressed: () => edit(q),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(s == 'published' ? 'ویرایش نسخه منتشرشده' : 'ویرایش'),
                      ),
                      if (s == 'draft') TextButton.icon(onPressed: () => changeStatus(q, 'review'),
                        icon: const Icon(Icons.fact_check_outlined), label: const Text('ارسال برای بازبینی')),
                      if (s == 'review') FilledButton.icon(onPressed: () => changeStatus(q, 'published'),
                        icon: const Icon(Icons.publish_rounded), label: const Text('انتشار')),
                    ]),
                  ],
                ]),
              ));
            }),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('نمایش ${offset + (shown.isEmpty ? 0 : 1)} تا ${offset + shown.length} از $totalCount',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              Row(children: [
                IconButton(tooltip: 'صفحه قبل', onPressed: offset > 0 ? () { setState(() => offset = (offset - pageSize).clamp(0, totalCount).toInt()); load(); } : null,
                  icon: const Icon(Icons.chevron_right_rounded)),
                IconButton(tooltip: 'صفحه بعد', onPressed: offset + pageSize < totalCount ? () { setState(() => offset += pageSize); load(); } : null,
                  icon: const Icon(Icons.chevron_left_rounded)),
              ]),
            ]),
            const SizedBox(height: 12),
            const Text('ویرایش سؤال منتشرشده، نسخه تازه‌ای می‌سازد و نسخه قبلی را برای حفظ سوابق مسابقات بایگانی می‌کند. تمام تغییرات در تاریخچه مدیریتی ثبت می‌شوند.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.8)),
          ])),
    );
  }

  Widget stat(String label, int value, Color color) => Expanded(child: Container(
    margin: const EdgeInsetsDirectional.only(end: 6), padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xFF27314D))),
    child: Column(children: [
      Text(value.toString(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: color)),
      const SizedBox(height: 3), Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
    ]),
  ));
}

class QuestionEditor extends StatefulWidget {
  const QuestionEditor({super.key, required this.categories, required this.sources, this.question});
  final List<Map<String, dynamic>> categories, sources;
  final Map<String, dynamic>? question;
  @override
  State<QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<QuestionEditor> {
  final client = Supabase.instance.client;
  final formKey = GlobalKey<FormState>();
  late final TextEditingController prompt, explanation, url, excerpt;
  late final List<TextEditingController> options;
  late final List<Map<String, dynamic>> additionalSources;
  String? categoryId, sourceId;
  int difficulty = 2, correct = 0;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    prompt = TextEditingController(text: q?['prompt_fa']?.toString() ?? '');
    explanation = TextEditingController(text: q?['explanation_fa']?.toString() ?? '');
    categoryId = q?['category_id']?.toString() ?? (widget.categories.isEmpty ? null : widget.categories.first['id'].toString());
    difficulty = (q?['difficulty'] as num?)?.toInt() ?? 2;
    final oldOptions = (q?['options'] as List?)?.cast<Map>() ?? const [];
    options = List.generate(4, (i) => TextEditingController(text: i < oldOptions.length ? oldOptions[i]['text_fa']?.toString() ?? '' : ''));
    final index = oldOptions.indexWhere((o) => o['is_correct'] == true);
    if (index >= 0) correct = index;
    final oldSources = (q?['sources'] as List?)?.map((s) => Map<String, dynamic>.from(s as Map)).toList() ?? <Map<String, dynamic>>[];
    additionalSources = oldSources.skip(1).toList();
    sourceId = oldSources.isNotEmpty ? oldSources.first['knowledge_source_id']?.toString()
        : (widget.sources.isEmpty ? null : widget.sources.first['id'].toString());
    url = TextEditingController(text: oldSources.isEmpty ? '' : oldSources.first['source_url']?.toString() ?? '');
    excerpt = TextEditingController(text: oldSources.isEmpty ? '' : oldSources.first['supporting_excerpt']?.toString() ?? '');
  }

  @override
  void dispose() {
    prompt.dispose(); explanation.dispose(); url.dispose(); excerpt.dispose();
    for (final c in options) { c.dispose(); }
    super.dispose();
  }

  String? requiredText(String? v) => v == null || v.trim().isEmpty ? 'این فیلد الزامی است.' : null;

  Future<void> save() async {
    if (!formKey.currentState!.validate()) return;
    if (categoryId == null || sourceId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('دسته‌بندی و ناشر منبع را انتخاب کن.')));
      return;
    }
    setState(() => saving = true);
    try {
      final payload = <String, dynamic>{
        if (widget.question != null) 'id': widget.question!['id'],
        'category_id': categoryId, 'prompt_fa': prompt.text.trim(),
        'explanation_fa': explanation.text.trim(), 'difficulty': difficulty,
        'options': List.generate(4, (i) => {'text_fa': options[i].text.trim(), 'is_correct': i == correct}),
        'sources': [
          {
            'knowledge_source_id': sourceId, 'source_url': url.text.trim(),
            'supporting_excerpt': excerpt.text.trim(), 'supports_answer': true,
          },
          ...additionalSources.map((source) => {
            'knowledge_source_id': source['knowledge_source_id'],
            'source_url': source['source_url'],
            'supporting_excerpt': source['supporting_excerpt'],
            'supports_answer': source['supports_answer'] ?? false,
          }),
        ],
      };
      final isPublished = widget.question?['status'] == 'published';
      if (isPublished) {
        await client.rpc('revise_published_question', params: {'p_question': payload});
      } else {
        await client.rpc('save_question_draft', params: {'p_question': payload});
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ذخیره انجام نشد: ' + e.toString())));
      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(
      widget.question == null ? 'ثبت سؤال جدید' :
      widget.question!['status'] == 'published' ? 'ویرایش نسخه منتشرشده' : 'ویرایش سؤال',
    )),
    body: Form(key: formKey, child: ListView(padding: const EdgeInsets.all(18), children: [
      DropdownButtonFormField<String>(
        value: categoryId, decoration: const InputDecoration(labelText: 'دسته‌بندی'),
        items: widget.categories.map((c) => DropdownMenuItem(value: c['id'].toString(), child: Text(c['title_fa'].toString()))).toList(),
        onChanged: (v) => setState(() => categoryId = v)),
      const SizedBox(height: 12),
      TextFormField(controller: prompt, validator: requiredText, minLines: 2, maxLines: 4,
        decoration: const InputDecoration(labelText: 'متن سؤال', alignLabelWithHint: true)),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        value: difficulty, decoration: const InputDecoration(labelText: 'درجه دشواری'),
        items: List.generate(5, (i) => DropdownMenuItem(value: i + 1, child: Text(['خیلی آسان','آسان','متوسط','سخت','خیلی سخت'][i]))),
        onChanged: (v) => setState(() => difficulty = v ?? 2)),
      const SizedBox(height: 18),
      const Text('گزینه‌ها', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ...List.generate(4, (i) => Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
        Radio<int>(value: i, groupValue: correct, onChanged: (v) => setState(() => correct = v ?? 0)),
        Expanded(child: TextFormField(controller: options[i], validator: requiredText,
          decoration: InputDecoration(labelText: 'گزینه ' + (i + 1).toString(), isDense: true))),
      ]))),
      const SizedBox(height: 18),
      TextFormField(controller: explanation, validator: (v) => v == null || v.trim().length < 20 ? 'توضیح باید حداقل ۲۰ نویسه داشته باشد.' : null,
        minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'توضیح پاسخ', alignLabelWithHint: true)),
      const SizedBox(height: 22),
      const Text('منبع و شواهد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      const SizedBox(height: 6),
      const Text('منابع اولیه و ثانویه معتبر برای تمام دسته‌بندی‌ها پذیرفته می‌شوند. ویکی‌پدیا نیز در همه موضوعات منبع ثانویه قابل‌استفاده است.', style: TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.7)),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        isExpanded: true,
        value: sourceId, decoration: const InputDecoration(labelText: 'ناشر / منبع معتبر (اولیه یا ثانویه)'),
        items: widget.sources.map((s) => DropdownMenuItem(
          value: s['id'].toString(),
          child: Text('${s['publisher']} (${s['trust_level'] == 'primary' ? 'اولیه' : 'ثانویه'})', maxLines: 1, overflow: TextOverflow.ellipsis),
        )).toList(),
        onChanged: (v) => setState(() => sourceId = v)),
      const SizedBox(height: 12),
      TextFormField(controller: url, validator: (v) => v == null || !v.startsWith('https://') ? 'نشانی معتبر HTTPS وارد کن.' : null,
        decoration: const InputDecoration(labelText: 'پیوند دقیق صفحه منبع')),
      const SizedBox(height: 12),
      TextFormField(controller: excerpt, validator: requiredText, minLines: 2, maxLines: 4,
        decoration: const InputDecoration(labelText: 'بخش پشتیبان از منبع', alignLabelWithHint: true)),
      const SizedBox(height: 24),
      FilledButton.icon(onPressed: saving ? null : save,
        icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded),
        label: Text(saving ? 'در حال ذخیره...' :
          widget.question?['status'] == 'published' ? 'ذخیره و انتشار نسخه جدید' : 'ذخیره پیش‌نویس')),
      const SizedBox(height: 8),
      Text(
        widget.question?['status'] == 'published'
          ? 'نسخه جدید پس از اعتبارسنجی منتشر می‌شود. نسخه قبلی برای مسابقات گذشته حفظ خواهد شد.'
          : 'ذخیره سؤال آن را منتشر نمی‌کند. پس از بررسی محتوا و منبع، آن را به صف بازبینی بفرست و سپس منتشر کن.',
        textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8),
      ),
    ])),
  );
}
