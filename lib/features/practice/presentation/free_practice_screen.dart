import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../missions/presentation/missions_screen.dart';
import '../../store/presentation/game_item_shop_screen.dart';

class FreePracticeScreen extends StatefulWidget {
  const FreePracticeScreen({super.key});

  @override
  State<FreePracticeScreen> createState() => _FreePracticeScreenState();
}

class _FreePracticeScreenState extends State<FreePracticeScreen> {
  final _client = Supabase.instance.client;
  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _result;
  String? _selectedCategoryId;
  String? _sessionId;
  List<Map<String, dynamic>> _questions = [];
  final List<Map<String, dynamic>> _answerReviews = [];
  List<Map<String, dynamic>> _historySessions = [];
  Map<String, dynamic>? _feedback;
  String? _selectedOptionId;
  final Set<String> _removedOptionIds = {};
  Map<String, int> _itemQuantities = {};
  int _questionCount = 10;
  int _index = 0;
  bool _loading = true;
  bool _busy = false;
  bool _showReview = false;
  bool _showHistory = false;
  bool _showAnalytics = false;
  bool _analyticsLoading = false;
  Map<String, dynamic>? _analytics;
  bool _historyLoading = false;
  String? _error;
  DateTime? _questionStartedAt;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('get_free_practice_overview');
      if (!mounted) return;
      setState(() {
        _overview = Map<String, dynamic>.from(raw as Map);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'دریافت اطلاعات تمرین آزاد انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Future<void> _loadItemInventory() async {
    try {
      final raw = await _client.rpc('get_my_game_item_inventory');
      final data = Map<String, dynamic>.from(raw as Map);
      final items = Map<String, dynamic>.from(data['items'] as Map? ?? const {});
      if (!mounted) return;
      setState(() {
        _itemQuantities = items.map((key, value) =>
          MapEntry(key, (value as num).toInt()));
      });
    } catch (error) {
      debugPrint('Item inventory load failed: $error');
    }
  }

  Future<void> _usePracticeItem(String itemKey) async {
    if (_busy || _feedback != null || _sessionId == null) return;
    if ((_itemQuantities[itemKey] ?? 0) < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('از این آیتم در انبارت نداری.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final raw = await _client.rpc('use_free_practice_item', params: {
        'p_session_id': _sessionId,
        'p_question_id': _questions[_index]['question_id'],
        'p_item_key': itemKey,
      });
      final result = Map<String, dynamic>.from(raw as Map);
      final removed = (result['removed_option_ids'] as List? ?? const [])
        .map((id) => id.toString()).toList();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _itemQuantities[itemKey] = (result['quantity_remaining'] as num?)?.toInt() ?? 0;
        _removedOptionIds.addAll(removed);
      });
      if (itemKey == 'skip_question') {
        await _next();
      } else {
        final message = itemKey == 'remove_two_options'
          ? 'دو گزینه نادرست حذف شدند.'
          : 'یک گزینه نادرست حذف شد.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      final message = error.code == '22003'
        ? 'موجودی این آیتم تمام شده است.'
        : error.code == '55000'
          ? 'این ابزار در وضعیت فعلی سؤال قابل استفاده نیست.'
          : 'استفاده از آیتم انجام نشد.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      await _loadItemInventory();
    } catch (error) {
      debugPrint('Practice item use failed: $error');
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ارتباط با انبار برقرار نشد.')),
      );
    }
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('start_free_practice', params: {
        'p_category_id': _selectedCategoryId,
        'p_question_count': _questionCount,
      });
      final data = Map<String, dynamic>.from(raw as Map);
      final questions = (data['questions'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _sessionId = data['session_id'].toString();
        _questions = questions;
        _answerReviews.clear();
        _removedOptionIds.clear();
        _showReview = false;
        _index = 0;
        _feedback = null;
        _selectedOptionId = null;
        _result = null;
        _questionStartedAt = DateTime.now();
        _busy = false;
      });
      await _loadItemInventory();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'شروع تمرین ممکن نشد. اتصال را بررسی کن و دوباره تلاش کن.';
      });
    }
  }

  Future<void> _answer(Map<String, dynamic> option) async {
    if (_busy || _feedback != null || _sessionId == null) return;
    final question = _questions[_index];
    final optionId = option['id'].toString();
    setState(() {
      _busy = true;
      _selectedOptionId = optionId;
    });
    try {
      final elapsed = _questionStartedAt == null
          ? 0
          : DateTime.now().difference(_questionStartedAt!).inMilliseconds;
      final raw = await _client.rpc('submit_free_practice_answer', params: {
        'p_session_id': _sessionId,
        'p_question_id': question['question_id'],
        'p_selected_option_id': optionId,
        'p_response_time_ms': elapsed.clamp(0, 300000).toInt(),
      });
      if (!mounted) return;
      final feedback = Map<String, dynamic>.from(raw as Map);
      setState(() {
        _feedback = feedback;
        _answerReviews.add({
          'question': Map<String, dynamic>.from(question),
          'selected_option_id': optionId,
          'feedback': feedback,
        });
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _selectedOptionId = null;
        _error = 'ثبت پاسخ انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Future<void> _next() async {
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _feedback = null;
        _selectedOptionId = null;
        _removedOptionIds.clear();
        _questionStartedAt = DateTime.now();
        _error = null;
      });
      return;
    }
    await _complete();
  }

  Future<void> _complete() async {
    if (_busy || _sessionId == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('complete_free_practice', params: {
        'p_session_id': _sessionId,
      });
      if (!mounted) return;
      setState(() {
        _result = Map<String, dynamic>.from(raw as Map);
        _busy = false;
      });
      await _loadOverview();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'ثبت نتیجه و محاسبه پاداش انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  void _backToLobby() {
    setState(() {
      _sessionId = null;
      _questions = [];
      _answerReviews.clear();
      _showReview = false;
      _showHistory = false;
      _feedback = null;
      _selectedOptionId = null;
      _result = null;
      _index = 0;
      _error = null;
    });
    _loadOverview();
  }

  String _digits(Object? value) {
    final raw = value?.toString() ?? '۰';
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return raw.split('').map((char) {
      final index = latin.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }

  List<Map<String, dynamic>> get _categories {
    final raw = _overview?['categories'];
    if (raw is! List) return [];
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final inSession = _sessionId != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تمرین آزاد'),
        actions: [
          if (!inSession && !_loading)
            IconButton(
              tooltip: 'به‌روزرسانی',
              onPressed: _loadOverview,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading && _overview == null
            ? const Center(child: CircularProgressIndicator())
            : _showReview
                ? _buildAnswerReview()
                : _showAnalytics
                    ? _buildAnalytics()
                    : _showHistory
                    ? _buildHistory()
                    : _result != null
                    ? _buildResult()
                    : inSession
                        ? _buildQuestion()
                        : _buildLobby(),
      ),
    );
  }

  Widget _buildLobby() {
    final earned = (_overview?['earned_today'] as num?)?.toInt() ?? 0;
    final remaining = (_overview?['remaining_today'] as num?)?.toInt() ?? 50;
    final totalSessions = (_overview?['total_sessions'] as num?)?.toInt() ?? 0;
    final totalCorrect = (_overview?['total_correct'] as num?)?.toInt() ?? 0;
    final categories = _categories;

    return RefreshIndicator(
      onRefresh: _loadOverview,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
        children: [
          _heroCard(earned, remaining),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _statCard('جلسه‌های کامل‌شده', _digits(totalSessions), Icons.history_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _statCard('پاسخ‌های صحیح', _digits(totalCorrect), Icons.check_circle_outline_rounded)),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GameItemShopScreen()),
            ),
            icon: const Icon(Icons.shopping_bag_rounded),
            label: const Text('فروشگاه آیتم‌ها و ظاهرهای ویژه'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accent,
              side: BorderSide(color: AppTheme.accent.withValues(alpha: .55)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          ),
          const SizedBox(height: 9),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const MissionsScreen()),
            ),
            icon: const Icon(Icons.workspace_premium_rounded),
            label: const Text('مأموریت‌ها و دستاوردهای تمرین'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accent,
              side: BorderSide(color: AppTheme.accent.withValues(alpha: .45)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          ),
          const SizedBox(height: 9),
          OutlinedButton.icon(
            onPressed: _analyticsLoading ? null : _openAnalytics,
            icon: _analyticsLoading
                ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.insights_rounded),
            label: const Text('آمار و تحلیل پیشرفت'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accent,
              side: BorderSide(color: AppTheme.primary.withValues(alpha: .65)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          ),
          const SizedBox(height: 9),
          OutlinedButton.icon(
            onPressed: _historyLoading ? null : _openHistory,
            icon: _historyLoading
                ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.history_rounded),
            label: const Text('تاریخچه تمرین‌های من'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accent,
              side: BorderSide(color: AppTheme.accent.withValues(alpha: .45)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          ),
          const SizedBox(height: 24),
          Text('تنظیم تمرین', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('اختر دسته‌بندی سؤال‌ها', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _digits(categories.length) + ' دسته',
                          style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'موضوعی را که دوست داری انتخاب کن یا از تمام موضوعات سؤال بگیر.',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7),
                  ),
                  const SizedBox(height: 13),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: categories.length + 1,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 9,
                      crossAxisSpacing: 9,
                      childAspectRatio: 2.65,
                    ),
                    itemBuilder: (context, index) {
                      final isAll = index == 0;
                      final category = isAll ? null : categories[index - 1];
                      final id = isAll ? null : category!['id'].toString();
                      final selected = _selectedCategoryId == id;
                      final title = isAll ? 'همه دسته‌ها' : category!['title_fa'].toString();
                      final count = isAll
                          ? categories.fold<int>(
                              0,
                              (sum, item) => sum + ((item['question_count'] as num?)?.toInt() ?? 0),
                            )
                          : ((category!['question_count'] as num?)?.toInt() ?? 0);
                      return Material(
                        color: selected
                            ? AppTheme.primary.withValues(alpha: .22)
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(15),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(15),
                          onTap: _busy
                              ? null
                              : () => setState(() => _selectedCategoryId = id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: selected ? AppTheme.accent : Colors.white12,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 31,
                                  height: 31,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppTheme.accent.withValues(alpha: .18)
                                        : Colors.white.withValues(alpha: .055),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    isAll ? Icons.auto_awesome_rounded : Icons.category_rounded,
                                    size: 17,
                                    color: selected ? AppTheme.accent : AppTheme.textMuted,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: selected ? Colors.white : AppTheme.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _digits(count) + ' سؤال',
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: selected ? AppTheme.accent : AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(Icons.check_circle_rounded, color: AppTheme.accent, size: 16),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  const Text('تعداد سؤال در هر جلسه', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [10, 15, 20].map((count) => ChoiceChip(
                      label: Text(_digits(count)),
                      selected: _questionCount == count,
                      onSelected: _busy ? null : (_) => setState(() => _questionCount = count),
                    )).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy || categories.isEmpty ? null : _start,
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(_busy ? 'در حال آماده‌سازی...' : 'شروع تمرین'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _errorCard(_error!),
          ],
          if (categories.isEmpty && _error == null)
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Text('در حال حاضر سؤالی برای تمرین آزاد در دسترس نیست.', textAlign: TextAlign.center),
            ),
          const SizedBox(height: 16),
          const Text(
            'سؤال‌های این بخش از بانک تمرینی انتخاب می‌شوند و نتیجه آن‌ها در رتبه‌بندی مسابقات رسمی محاسبه نمی‌شود.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8),
          ),
        ],
      ),
    );
  }

  Widget _heroCard(int earned, int remaining) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF49358A), Color(0xFF1A203B), Color(0xFF171B30)],
        ),
        border: Border.all(color: AppTheme.accent.withValues(alpha: .32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: AppTheme.accent, size: 27),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('دانشت رو تقویت کن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 3),
                    Text('تمرین کن و سکه جمع کن', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFC96B), size: 30),
            ],
          ),
          const SizedBox(height: 18),
          const Text('هر پاسخ صحیح = ۱ سکه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 5),
          const Text('تا سقف ۵۰ سکه در هر روز', style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 5),
          const Text('هر سؤال در هر روز فقط یک بار پاداش دارد.', style: TextStyle(color: Colors.white60, fontSize: 10)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: (earned / 50).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: .12),
              valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('دریافت امروز: ' + _digits(earned) + ' از ۵۰', style: const TextStyle(color: Colors.white70, fontSize: 11)),
              Text('باقی‌مانده: ' + _digits(remaining), style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 11, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.accent, size: 22),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(title, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _practiceItemButton(String key, String title, IconData icon) {
    final quantity = _itemQuantities[key] ?? 0;
    return OutlinedButton(
      onPressed: _busy || _feedback != null || quantity < 1
        ? null : () => _usePracticeItem(key),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        side: BorderSide(color: AppTheme.accent.withValues(alpha: .35)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: AppTheme.accent),
        const SizedBox(width: 5),
        Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
        const SizedBox(width: 5),
        Text('×' + _digits(quantity), style: const TextStyle(fontSize: 10, color: AppTheme.accent)),
      ]),
    );
  }

  Widget _buildQuestion() {
    final question = _questions[_index];
    final options = (question['options'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .where((item) => !_removedOptionIds.contains(item['id'].toString()))
        .toList();
    final answered = _feedback != null;
    final correctOption = Map<String, dynamic>.from(
      (_feedback?['correct_option'] as Map?) ?? const {},
    );
    final correctId = correctOption['id']?.toString();
    final isCorrect = _feedback?['is_correct'] == true;
    final progress = (_index + (answered ? 1 : 0)) / _questions.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppTheme.primary.withValues(alpha: .35)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_rounded, color: AppTheme.accent, size: 14),
                  SizedBox(width: 6),
                  Text('تمرین آزاد', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const Spacer(),
            Text(
              'پرسش ' + _digits(_index + 1) + ' از ' + _digits(_questions.length),
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 13),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 9,
            backgroundColor: AppTheme.surface,
            valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
          ),
        ),
        const SizedBox(height: 7),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              answered ? 'پاسخ ثبت شد' : 'با دقت پاسخ بده',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
            ),
            Text(
              _digits((progress * 100).round()) + '٪',
              style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w900),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.fromLTRB(19, 19, 19, 21),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFF30265D), Color(0xFF20243D), Color(0xFF191F34)],
            ),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: AppTheme.accent.withValues(alpha: .28)),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withValues(alpha: .13),
                blurRadius: 22,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.help_outline_rounded, color: AppTheme.accent, size: 19),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    'سؤال ' + _digits(_index + 1),
                    style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w900, fontSize: 12),
                  ),
                  const Spacer(),
                  if (answered)
                    Icon(
                      isCorrect ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                      color: isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE7A45F),
                      size: 20,
                    )
                  else
                    const Text('۴ گزینه', style: TextStyle(color: Colors.white54, fontSize: 10)),
                ],
              ),
              const SizedBox(height: 15),
              Text(
                question['prompt_fa']?.toString() ?? '',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.95, color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!answered)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.primary.withValues(alpha: .25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ابزارهای کمکی', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _practiceItemButton('remove_two_options', 'حذف دو گزینه', Icons.filter_2_rounded),
                    _practiceItemButton('question_hint', 'حذف یک گزینه', Icons.lightbulb_rounded),
                    _practiceItemButton('skip_question', 'عبور از سؤال', Icons.skip_next_rounded),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        ...options.asMap().entries.map((entry) {
          final option = entry.value;
          final id = option['id'].toString();
          final selected = _selectedOptionId == id;
          final isAnswer = correctId == id;
          Color? borderColor;
          Color? background;
          if (answered && isAnswer) {
            borderColor = const Color(0xFF43C98A);
            background = const Color(0xFF43C98A).withValues(alpha: .12);
          } else if (answered && selected && !isCorrect) {
            borderColor = const Color(0xFFE77979);
            background = const Color(0xFFE77979).withValues(alpha: .10);
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: background ?? AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: answered || _busy ? null : () => _answer(option),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor ?? const Color(0xFF2A3450)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              (borderColor ?? AppTheme.primary).withValues(alpha: .25),
                              (borderColor ?? AppTheme.primary).withValues(alpha: .10),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Text(
                          _persianLetter(entry.key),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13,
                            color: borderColor ?? AppTheme.accent),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          option['text_fa']?.toString() ?? '',
                          style: TextStyle(
                            height: 1.65,
                            fontSize: 13,
                            fontWeight: selected || isAnswer ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (answered && isAnswer)
                        const Icon(Icons.check_circle_rounded, color: Color(0xFF43C98A), size: 21)
                      else if (answered && selected)
                        const Icon(Icons.cancel_rounded, color: Color(0xFFE77979), size: 21)
                      else if (_busy && selected)
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      else if (!answered)
                        Icon(
                          selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          color: selected ? AppTheme.accent : Colors.white24,
                          size: 19,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        if (answered) ...[
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE77979)).withValues(alpha: .10),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: (isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE77979)).withValues(alpha: .45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(isCorrect ? Icons.check_circle_rounded : Icons.info_rounded,
                      color: isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE7A45F)),
                    const SizedBox(width: 8),
                    Text(isCorrect ? 'آفرین! پاسخ درست بود' : 'پاسخ درست این بود',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(correctOption['text_fa']?.toString() ?? '',
                  style: const TextStyle(color: Color(0xFF43C98A), fontWeight: FontWeight.w700)),
                if ((_feedback?['explanation_fa']?.toString() ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_feedback!['explanation_fa'].toString(),
                    style: const TextStyle(height: 1.8, fontSize: 12)),
                ],
                if ((_feedback?['source_excerpt']?.toString() ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('بخشی از منبع', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  const SizedBox(height: 5),
                  Text(_feedback!['source_excerpt'].toString(),
                    style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8)),
                ],
                if ((_feedback?['source_title']?.toString() ?? '').isNotEmpty) ...[
                  const Divider(height: 22),
                  Text('منبع: ' + _feedback!['source_title'].toString(),
                    style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  if ((_feedback?['source_url']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 5),
                    SelectableText(_feedback!['source_url'].toString(),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(color: AppTheme.accent, fontSize: 10)),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _next,
              icon: Icon(_index + 1 == _questions.length ? Icons.flag_rounded : Icons.arrow_back_rounded),
              label: Text(_index + 1 == _questions.length ? 'پایان تمرین و دریافت سکه' : 'سؤال بعدی'),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          _errorCard(_error!),
        ],
      ],
    );
  }

  Widget _buildResult() {
    final correct = (_result?['correct_answers'] as num?)?.toInt() ?? 0;
    final answered = (_result?['answered_questions'] as num?)?.toInt() ?? 0;
    final total = (_result?['question_count'] as num?)?.toInt() ?? _questions.length;
    final coins = (_result?['earned_coins'] as num?)?.toInt() ?? 0;
    final remaining = (_result?['remaining_today'] as num?)?.toInt();
    final incorrect = (answered - correct).clamp(0, answered);
    final accuracy = answered == 0 ? 0.0 : (correct / answered).clamp(0.0, 1.0);
    final accuracyLabel = answered == 0
        ? 'بدون پاسخ'
        : accuracy >= .8
            ? 'عملکرد درخشان!'
            : accuracy >= .5
                ? 'خوب پیش رفتی!'
                : 'هر تمرین، یک قدم جلوتر';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF3B2C70), Color(0xFF252541), Color(0xFF1B2138)],
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppTheme.accent.withValues(alpha: .3)),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withValues(alpha: .16),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.accent.withValues(alpha: .15),
                      border: Border.all(color: AppTheme.accent.withValues(alpha: .55), width: 2),
                    ),
                    child: const Icon(Icons.emoji_events_rounded, color: AppTheme.accent, size: 43),
                  ),
                  const SizedBox(height: 17),
                  const Text(
                    'تمرین به پایان رسید!',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'از ' + _digits(total) + ' سؤال، به ' + _digits(answered) + ' سؤال پاسخ دادی.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.7),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 92,
                        height: 92,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: accuracy,
                                strokeWidth: 8,
                                strokeCap: StrokeCap.round,
                                backgroundColor: Colors.white.withValues(alpha: .12),
                                valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _digits((accuracy * 100).round()) + '٪',
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                                ),
                                const Text('دقت پاسخ', style: TextStyle(fontSize: 9, color: Colors.white70)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              accuracyLabel,
                              style: const TextStyle(color: AppTheme.accent, fontSize: 14, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'نتیجه امروزت ثبت شد. با تمرین بیشتر می‌تونی رکورد بهتری بسازی.',
                              style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.8),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 17),
            Row(
              children: [
                Expanded(
                  child: _resultMetric('پاسخ صحیح', _digits(correct), const Color(0xFF43C98A)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _resultMetric('پاسخ نادرست', _digits(incorrect), const Color(0xFFE77979)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: _resultMetric('سکه دریافتی', _digits(coins), AppTheme.accent),
                ),
              ],
            ),
            if (remaining != null) ...[
              const SizedBox(height: 13),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.primary.withValues(alpha: .3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.accent, size: 19),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text('ظرفیت پاداش روزانه باقی‌مانده', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                    ),
                    Text(
                      _digits(remaining) + ' سکه',
                      style: const TextStyle(color: AppTheme.accent, fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _answerReviews.isEmpty
                    ? null
                    : () => setState(() => _showReview = true),
                icon: const Icon(Icons.fact_check_rounded),
                label: Text('مرور پاسخ‌ها (' + _digits(_answerReviews.length) + ')'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.accent,
                  side: BorderSide(color: AppTheme.accent.withValues(alpha: .55)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _backToLobby,
                icon: const Icon(Icons.replay_rounded),
                label: const Text('شروع تمرین جدید'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAnalytics() async {
    setState(() {
      _analyticsLoading = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('get_free_practice_analytics');
      if (!mounted) return;
      setState(() {
        _analytics = Map<String, dynamic>.from(raw as Map);
        _showAnalytics = true;
        _analyticsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _analyticsLoading = false;
        _error = 'دریافت آمار تمرین‌ها انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Widget _buildAnalytics() {
    final totals = Map<String, dynamic>.from(_analytics?['totals'] as Map? ?? {});
    final daily = (_analytics?['daily'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final categories = (_analytics?['categories'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final best = Map<String, dynamic>.from(_analytics?['best_session'] as Map? ?? {});
    final maxCorrect = daily.fold<int>(
      1,
      (maximum, item) => maximum > ((item['correct'] as num?)?.toInt() ?? 0)
          ? maximum
          : ((item['correct'] as num?)?.toInt() ?? 0),
    );
    final accuracy = (totals['accuracy'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => setState(() => _showAnalytics = false),
              icon: const Icon(Icons.arrow_forward_rounded),
              tooltip: 'بازگشت',
            ),
            const Expanded(
              child: Text('تحلیل عملکرد', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            ),
            IconButton(
              onPressed: _analyticsLoading ? null : _openAnalytics,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'به‌روزرسانی',
            ),
          ],
        ),
        if (_error != null) _errorCard(_error!),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF33205F), Color(0xFF171B37)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.accent.withValues(alpha: .35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('عملکرد کلی تو', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _digits(accuracy) + '٪',
                    style: const TextStyle(fontSize: 39, height: 1, color: AppTheme.accent, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(width: 9),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text('درصد پاسخ‌های صحیح', style: TextStyle(color: Colors.white70, fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              Row(
                children: [
                  Expanded(child: _analyticsMetric('جلسه', totals['sessions'], Icons.sports_esports_rounded)),
                  Expanded(child: _analyticsMetric('پاسخ', totals['answered'], Icons.quiz_rounded)),
                  Expanded(child: _analyticsMetric('صحیح', totals['correct'], Icons.check_circle_rounded)),
                  Expanded(child: _analyticsMetric('سکه', totals['coins'], Icons.monetization_on_rounded)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _analyticsSectionTitle('روند ۱۴ روز اخیر', 'تعداد پاسخ‌های صحیح در هر روز'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white10),
          ),
          child: SizedBox(
            height: 150,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: daily.map((item) {
                final correct = (item['correct'] as num?)?.toInt() ?? 0;
                final sessions = (item['sessions'] as num?)?.toInt() ?? 0;
                final date = DateTime.tryParse(item['day']?.toString() ?? '');
                final label = date == null ? '' : _digits(date.day);
                final barHeight = correct == 0 ? 3.0 : (correct / maxCorrect * 92).clamp(7.0, 92.0);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(correct == 0 ? '' : _digits(correct), style: const TextStyle(fontSize: 8, color: AppTheme.textMuted)),
                        const SizedBox(height: 4),
                        Container(
                          height: barHeight,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppTheme.primary, AppTheme.accent],
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(label, style: const TextStyle(fontSize: 8, color: AppTheme.textMuted)),
                        if (sessions > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            width: 4,
                            height: 4,
                            decoration: const BoxDecoration(color: AppTheme.accent, shape: BoxShape.circle),
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 18),
        _analyticsSectionTitle('عملکرد در دسته‌بندی‌ها', 'مقایسه دقت پاسخ‌ها در هر موضوع'),
        const SizedBox(height: 10),
        if (categories.isEmpty)
          _analyticsEmpty('با تکمیل چند تمرین، تحلیل دسته‌بندی‌ها نمایش داده می‌شود.')
        else
          ...categories.map((item) {
            final percent = (item['accuracy'] as num?)?.toInt() ?? 0;
            final answered = (item['answered'] as num?)?.toInt() ?? 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(item['category_title']?.toString() ?? 'بدون دسته‌بندی',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                      Text(_digits(percent) + '٪',
                        style: const TextStyle(color: AppTheme.accent, fontSize: 13, fontWeight: FontWeight.w900)),
                    ],
                  ),
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (percent / 100).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: Colors.white10,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accent),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _digits(item['sessions']) + ' جلسه، ' + _digits(answered) + ' پاسخ',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 9),
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 9),
        _analyticsSectionTitle('بهترین رکورد شخصی', 'بالاترین دقت ثبت‌شده در یک جلسه'),
        const SizedBox(height: 10),
        best.isEmpty
            ? _analyticsEmpty('هنوز رکوردی ثبت نشده است.')
            : Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: .35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.emoji_events_rounded, color: AppTheme.accent, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_digits(best['accuracy']) + '٪ دقت',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppTheme.accent)),
                          const SizedBox(height: 3),
                          Text(
                            _digits(best['correct']) + ' پاسخ صحیح از ' + _digits(best['answered']),
                            style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.workspace_premium_rounded, color: AppTheme.accent),
                  ],
                ),
              ),
      ],
    );
  }

  Widget _analyticsMetric(String title, Object? value, IconData icon) {
    return Column(
      children: [
        Icon(icon, size: 16, color: AppTheme.accent),
        const SizedBox(height: 5),
        Text(_digits(value), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
        const SizedBox(height: 3),
        Text(title, style: const TextStyle(fontSize: 9, color: Colors.white70)),
      ],
    );
  }

  Widget _analyticsSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(fontSize: 10, color: AppTheme.textMuted)),
      ],
    );
  }

  Widget _analyticsEmpty(String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Text(message, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.7)),
    );
  }

  Future<void> _openHistory() async {
    setState(() {
      _historyLoading = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('get_free_practice_history', params: {
        'p_limit': 50,
        'p_offset': 0,
      });
      final sessions = (raw as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _historySessions = sessions;
        _showHistory = true;
        _historyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _error = 'دریافت تاریخچه تمرین‌ها انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  Future<void> _openHistoricalReview(Map<String, dynamic> session) async {
    setState(() {
      _historyLoading = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc('get_free_practice_session_review', params: {
        'p_session_id': session['session_id'],
      });
      final reviews = (raw as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _answerReviews
          ..clear()
          ..addAll(reviews);
        _result = {
          'correct_answers': session['correct_answers'],
          'answered_questions': session['answered_questions'],
          'question_count': session['question_count'],
          'earned_coins': session['earned_coins'],
        };
        _showHistory = false;
        _showReview = true;
        _historyLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _error = 'بارگذاری پاسخ‌های این جلسه انجام نشد.';
      });
    }
  }

  String _formatHistoryDate(Object? value) {
    if (value == null) return 'تاریخ نامشخص';
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return 'تاریخ نامشخص';
    final dateText = _digits(date.year) + '/' +
        _digits(date.month.toString().padLeft(2, '0')) + '/' +
        _digits(date.day.toString().padLeft(2, '0'));
    final timeText = _digits(date.hour.toString().padLeft(2, '0')) + ':' +
        _digits(date.minute.toString().padLeft(2, '0'));
    return dateText + '، ساعت ' + timeText;
  }

  Widget _buildHistory() {
    return Column(
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
            child: _errorCard(_error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 18, 12),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _showHistory = false),
                icon: const Icon(Icons.arrow_forward_rounded),
                tooltip: 'بازگشت',
              ),
              const SizedBox(width: 5),
              const Expanded(
                child: Text('تاریخچه تمرین‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              Text(
                _digits(_historySessions.length) + ' جلسه',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        Expanded(
          child: _historySessions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history_rounded, size: 52, color: AppTheme.textMuted.withValues(alpha: .55)),
                        const SizedBox(height: 12),
                        const Text('هنوز تمرین تکمیل‌شده‌ای نداری.', style: TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        const Text(
                          'بعد از انجام اولین تمرین، گزارش آن اینجا ذخیره می‌شود.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.textMuted, fontSize: 11, height: 1.8),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 26),
                  itemCount: _historySessions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 11),
                  itemBuilder: (context, index) {
                    final session = _historySessions[index];
                    final correct = (session['correct_answers'] as num?)?.toInt() ?? 0;
                    final answered = (session['answered_questions'] as num?)?.toInt() ?? 0;
                    final total = (session['question_count'] as num?)?.toInt() ?? 0;
                    final coins = (session['earned_coins'] as num?)?.toInt() ?? 0;
                    final accuracy = answered == 0 ? 0 : (correct / answered * 100).round();

                    return Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.primary.withValues(alpha: .28)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.school_rounded, color: AppTheme.accent, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      session['category_title']?.toString() ?? 'همه دسته‌ها',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _formatHistoryDate(session['completed_at'] ?? session['started_at']),
                                      style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppTheme.accent.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _digits(accuracy) + '٪',
                                  style: const TextStyle(color: AppTheme.accent, fontSize: 12, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _historyStat(Icons.check_circle_rounded, _digits(correct) + ' از ' + _digits(answered), 'صحیح'),
                              const SizedBox(width: 15),
                              _historyStat(Icons.quiz_rounded, _digits(total), 'سؤال'),
                              const Spacer(),
                              _historyStat(Icons.monetization_on_rounded, _digits(coins), 'سکه'),
                            ],
                          ),
                          const SizedBox(height: 13),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _historyLoading ? null : () => _openHistoricalReview(session),
                              icon: const Icon(Icons.fact_check_rounded, size: 17),
                              label: const Text('مشاهده پاسخ‌ها'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.accent,
                                side: BorderSide(color: AppTheme.accent.withValues(alpha: .4)),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (_historyLoading)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
      ],
    );
  }

  Widget _historyStat(IconData icon, String value, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.accent),
        const SizedBox(width: 4),
        Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
        const SizedBox(width: 3),
        Text(label, style: const TextStyle(fontSize: 9, color: AppTheme.textMuted)),
      ],
    );
  }

  Widget _buildAnswerReview() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _showReview = false),
                icon: const Icon(Icons.arrow_forward_rounded),
                tooltip: 'بازگشت به نتیجه',
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('مرور پاسخ‌ها', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              Text(
                _digits(_answerReviews.length) + ' پاسخ',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        Expanded(
          child: _answerReviews.isEmpty
              ? const Center(
                  child: Text('پاسخی برای مرور ثبت نشده است.', style: TextStyle(color: AppTheme.textMuted)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
                  itemCount: _answerReviews.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 13),
                  itemBuilder: (context, index) {
                    final item = _answerReviews[index];
                    final question = Map<String, dynamic>.from(item['question'] as Map);
                    final feedback = Map<String, dynamic>.from(item['feedback'] as Map);
                    final options = (question['options'] as List? ?? const [])
                        .map((option) => Map<String, dynamic>.from(option as Map))
                        .toList();
                    final selectedId = item['selected_option_id']?.toString();
                    final correctOption = Map<String, dynamic>.from(
                      (feedback['correct_option'] as Map?) ?? const {},
                    );
                    final correctId = correctOption['id']?.toString();
                    final isCorrect = feedback['is_correct'] == true;
                    final explanation = feedback['explanation_fa']?.toString() ?? '';
                    final sourceTitle = feedback['source_title']?.toString() ?? '';
                    final sourceExcerpt = feedback['source_excerpt']?.toString() ?? '';
                    final sourceUrl = feedback['source_url']?.toString() ?? '';

                    return Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(
                          color: (isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE77979))
                              .withValues(alpha: .38),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'سؤال ' + _digits(index + 1),
                                  style: const TextStyle(
                                    color: AppTheme.accent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                                color: isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE77979),
                                size: 18,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                isCorrect ? 'درست' : 'نادرست',
                                style: TextStyle(
                                  color: isCorrect ? const Color(0xFF43C98A) : const Color(0xFFE77979),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            question['prompt_fa']?.toString() ?? '',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, height: 1.8),
                          ),
                          const SizedBox(height: 12),
                          ...options.map((option) {
                            final id = option['id']?.toString();
                            final selected = id == selectedId;
                            final correct = id == correctId;
                            final color = correct
                                ? const Color(0xFF43C98A)
                                : selected
                                    ? const Color(0xFFE77979)
                                    : Colors.white24;
                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 7),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: correct || selected ? .10 : .035),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: color.withValues(alpha: correct || selected ? .45 : .12)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      option['text_fa']?.toString() ?? '',
                                      style: TextStyle(
                                        fontSize: 11,
                                        height: 1.6,
                                        fontWeight: correct || selected ? FontWeight.w800 : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (correct)
                                    const Icon(Icons.check_circle_rounded, color: Color(0xFF43C98A), size: 17)
                                  else if (selected)
                                    const Icon(Icons.cancel_rounded, color: Color(0xFFE77979), size: 17),
                                ],
                              ),
                            );
                          }),
                          if (explanation.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'توضیح پاسخ',
                              style: TextStyle(color: AppTheme.accent, fontSize: 11, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 5),
                            Text(explanation, style: const TextStyle(fontSize: 11, height: 1.8)),
                          ],
                          if (sourceExcerpt.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              sourceExcerpt,
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.8),
                            ),
                          ],
                          if (sourceTitle.trim().isNotEmpty) ...[
                            const Divider(height: 20),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.menu_book_rounded, color: AppTheme.accent, size: 16),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('منبع', style: TextStyle(fontSize: 10, color: AppTheme.textMuted)),
                                      const SizedBox(height: 3),
                                      Text(sourceTitle, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      if (sourceUrl.trim().isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        SelectableText(
                                          sourceUrl,
                                          textDirection: TextDirection.ltr,
                                          style: const TextStyle(color: AppTheme.accent, fontSize: 9),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => setState(() => _showReview = false),
                icon: const Icon(Icons.assessment_rounded),
                label: const Text('بازگشت به نتیجه تمرین'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _resultMetric(String label, String value, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(String message) {
    return Card(
      color: const Color(0xFF3B252F),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFE77979)),
            const SizedBox(width: 9),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 12, height: 1.5))),
          ],
        ),
      ),
    );
  }

  String _persianLetter(int index) {
    const letters = ['الف', 'ب', 'ج', 'د'];
    return letters[index % letters.length];
  }
}
