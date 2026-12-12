import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class QuickMatchmakingScreen extends StatefulWidget {
  const QuickMatchmakingScreen({super.key});

  @override
  State<QuickMatchmakingScreen> createState() => _QuickMatchmakingScreenState();
}

class _QuickMatchmakingScreenState extends State<QuickMatchmakingScreen> {
  final _client = Supabase.instance.client;
  Timer? _pollTimer;
  bool _loading = true;
  bool _busy = false;
  bool _openingMatch = false;
  bool _polling = false;
  String _status = 'connecting';
  String? _error;
  int _waitSeconds = 0;
  int _queuePosition = 1;
  String _searchPhase = 'close';
  String _leagueTier = 'bronze';

  @override
  void initState() {
    super.initState();
    _joinQueue();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_loading && !_busy && !_openingMatch && !_polling) _refreshStatus();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _joinQueue() async {
    if (_busy || _openingMatch) return;
    setState(() {
      _busy = true;
      _loading = true;
      _error = null;
      _status = 'connecting';
    });
    try {
      final result = await _client.rpc('join_quick_matchmaking');
      if (!mounted) return;
      await _applyStatus(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _status = 'error';
      });
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _loading = false;
      });
    }
  }

  Future<void> _refreshStatus() async {
    if (_polling) return;
    _polling = true;
    try {
      final result = await _client.rpc('get_quick_matchmaking_status');
      if (!mounted) return;
      final data = Map<String, dynamic>.from(result as Map);
      if (data['status'] == 'not_queued') {
        await _joinQueue();
        return;
      }
      await _applyStatus(data);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyError(error);
        _status = 'error';
      });
    } finally {
      _polling = false;
    }
  }

  Future<void> _applyStatus(Map<String, dynamic> data) async {
    final status = data['status']?.toString() ?? 'error';
    if (status == 'matched') {
      final matchId = data['match_id']?.toString();
      if (matchId != null && matchId.isNotEmpty) {
        await _openMatch(matchId);
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _waitSeconds = (data['wait_seconds'] as num?)?.toInt() ?? _waitSeconds;
      _queuePosition = (data['queue_position'] as num?)?.toInt() ?? 1;
      _searchPhase = data['search_phase']?.toString() ?? _searchPhase;
      _leagueTier = data['league_tier']?.toString() ?? _leagueTier;
      _error = null;
    });
  }

  Future<void> _openMatch(String matchId) async {
    if (_openingMatch || !mounted) return;
    _openingMatch = true;
    _pollTimer?.cancel();
    try {
      await _client.rpc('acknowledge_quick_matchmaking');
    } catch (_) {
      // The match is already created; navigation must not depend on queue cleanup.
    }
    if (!mounted) return;
    context.go('/match/$matchId');
  }

  Future<void> _cancel() async {
    if (_busy) return;
    setState(() => _busy = true);
    _pollTimer?.cancel();
    try {
      await _client.rpc('cancel_quick_matchmaking');
    } catch (_) {
      // Stale waiting entries are removed by the server heartbeat timeout.
    }
    if (mounted) context.pop();
  }

  String _friendlyError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('not enough verified')) {
      return 'فعلاً سؤال معتبر کافی برای شروع مسابقه وجود ندارد.';
    }
    if (message.contains('temporarily restricted')) {
      return 'دسترسی این حساب به مسابقات رتبه‌دار موقتاً محدود شده است. جزئیات را از پشتیبانی پیگیری کن.';
    }
    if (message.contains('authentication')) {
      return 'نشست کاربری معتبر نیست. دوباره وارد حساب شو.';
    }
    if (message.contains('already have an active match')) {
      return 'در حال حاضر یک مسابقه فعال داری. ابتدا آن را به پایان برسان.';
    }
    return 'اتصال به سامانه مسابقه برقرار نشد. دوباره تلاش کن.';
  }

  String _formatWait(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    if (minutes == 0) return remainder.toString().padLeft(2, '0') + ' ثانیه';
    return minutes.toString().padLeft(2, '0') + ':' +
        remainder.toString().padLeft(2, '0');
  }

  String get _searchHint => switch (_searchPhase) {
        'expanded' => 'محدوده جست‌وجو کمی گسترده‌تر شده تا حریف مناسبی سریع‌تر پیدا شود.',
        'wide' => 'برای جلوگیری از انتظار طولانی، جست‌وجو اکنون لیگ‌های بیشتری را پوشش می‌دهد.',
        _ => 'در ابتدا بازیکنان نزدیک به سطح و رتبه لیگ تو در اولویت هستند.',
      };

  String get _leagueLabel => switch (_leagueTier) {
        'silver' => 'نقره‌ای',
        'gold' => 'طلایی',
        'platinum' => 'پلاتین',
        'diamond' => 'الماس',
        _ => 'برنز',
      };

  String _fa(String value) {
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return value.split('').map((char) {
      final index = latin.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final isError = _status == 'error';
    return Scaffold(
      appBar: AppBar(
        title: const Text('دوئل سریع رتبه‌دار'),
        leading: IconButton(
          tooltip: 'بازگشت و لغو جست‌وجو',
          onPressed: _cancel,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 116,
                    height: 116,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.primary.withValues(alpha: 0.18),
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.45),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      isError ? Icons.wifi_off_rounded : Icons.radar_rounded,
                      size: 58,
                      color: isError ? Colors.redAccent : AppTheme.accent,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    isError ? 'مشکلی پیش آمده' : 'در جست‌وجوی حریف رتبه‌دار',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isError
                        ? (_error ?? 'اتصال به مسابقه ناموفق بود.')
                        : 'این مسابقه در جدول فصل محاسبه می‌شود. لیگ فعلی: $_leagueLabel. $_searchHint',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      height: 1.8,
                    ),
                  ),
                  const SizedBox(height: 30),
                  if (_loading || _status == 'waiting')
                    const CircularProgressIndicator()
                  else if (isError)
                    FilledButton.icon(
                      onPressed: _joinQueue,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('تلاش دوباره'),
                    ),
                  if (!isError) ...[
                    const SizedBox(height: 26),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 18,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              color: AppTheme.accent,
                              size: 28,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('زمان انتظار',
                                      style: TextStyle(color: AppTheme.textMuted)),
                                  const SizedBox(height: 4),
                                  Text(
                                    _fa(_formatWait(_waitSeconds)),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const VerticalDivider(width: 24),
                            const Icon(Icons.groups_rounded,
                                color: AppTheme.accent, size: 28),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('جایگاه صف',
                                    style: TextStyle(color: AppTheme.textMuted)),
                                const SizedBox(height: 4),
                                Text(
                                  _fa(_queuePosition.toString()),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _cancel,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('لغو جست‌وجو'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
