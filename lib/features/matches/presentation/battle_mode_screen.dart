import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class BattleModeScreen extends StatefulWidget {
  const BattleModeScreen({super.key});

  @override
  State<BattleModeScreen> createState() => _BattleModeScreenState();
}

class _BattleModeScreenState extends State<BattleModeScreen> {
  final _client = Supabase.instance.client;
  final _roomCodeController = TextEditingController();
  int _capacity = 8;
  bool _creating = false;
  bool _joining = false;
  String? _error;

  @override
  void dispose() {
    _roomCodeController.dispose();
    super.dispose();
  }

  Future<void> _createRoom() async {
    if (_creating || _joining) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final result = await _client.rpc(
        'create_battle_room',
        params: {
          'p_max_players': _capacity,
          'p_question_count': 10,
          'p_per_question_seconds': 15,
        },
      );
      final data = Map<String, dynamic>.from(result as Map);
      final matchId = data['match_id']?.toString();
      if (matchId == null || matchId.isEmpty) {
        throw const FormatException('Missing battle room ID');
      }
      if (!mounted) return;
      context.push('/match/$matchId');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() => _error = _messageFor(error));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'ساخت اتاق نبرد انجام نشد. دوباره تلاش کن.');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _joinRoom() async {
    if (_creating || _joining) return;
    final code = _roomCodeController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() => _error = 'کد اتاق باید شش حرف یا عدد باشد.');
      return;
    }
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final result = await _client.rpc(
        'join_battle_room',
        params: {'p_room_code': code},
      );
      final matchId = result?.toString();
      if (matchId == null || matchId.isEmpty) {
        throw const FormatException('Missing battle room ID');
      }
      if (!mounted) return;
      context.push('/match/$matchId');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() => _error = _messageFor(error));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'ورود به اتاق انجام نشد. کد را بررسی کن.');
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  String _messageFor(PostgrestException error) {
    switch (error.code) {
      case '42501':
        return 'برای ورود به این اتاق، حساب کاربری معتبر لازم است.';
      case '55000':
        if (error.message.toLowerCase().contains('active match')) {
          return 'در حال حاضر یک مسابقه فعال داری.';
        }
        return 'این اتاق دیگر امکان پذیرش بازیکن ندارد.';
      case '54000':
        return 'ظرفیت این اتاق تکمیل شده است.';
      case 'P0002':
        return 'اتاقی با این کد پیدا نشد.';
      case '22023':
        return 'کد اتاق معتبر نیست.';
      default:
        return 'ارتباط با سرور برقرار نشد. دوباره تلاش کن.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _creating || _joining;
    return Scaffold(
      appBar: AppBar(title: const Text('نبرد گروهی')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
                  colors: [Color(0xFF174E55), Color(0xFF292653), Color(0xFF171E35)]),
                border: Border.all(color: const Color(0xFF39D6AE).withValues(alpha: .35)),
                boxShadow: [BoxShadow(color: const Color(0xFF16A78A).withValues(alpha: .12),
                  blurRadius: 25, offset: const Offset(0, 9))],
              ),
              child: Stack(children: [
                Positioned(left: -12, top: -12,
                  child: Icon(Icons.groups_rounded, size: 150,
                    color: Colors.white.withValues(alpha: .045))),
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Container(width: 54, height: 54,
                      decoration: BoxDecoration(color: const Color(0xFF39D6AE).withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: const Color(0xFF39D6AE).withValues(alpha: .4))),
                      child: const Icon(Icons.groups_rounded, color: Color(0xFF39D6AE), size: 31)),
                    const SizedBox(width: 12),
                    const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('میدان نبرد گروهی', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      SizedBox(height: 3),
                      Text('رقابت زنده با دوستان', style: TextStyle(color: Color(0xFFB7C8D1), fontSize: 11)),
                    ])),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: const Color(0xFF39D6AE).withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(20)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.circle, color: Color(0xFF39D6AE), size: 7),
                        SizedBox(width: 5),
                        Text('آنلاین', style: TextStyle(color: Color(0xFF39D6AE), fontSize: 10, fontWeight: FontWeight.w800)),
                      ])),
                  ]),
                  const SizedBox(height: 20),
                  const Text('دوستانت را به چالش بکش!',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, height: 1.5)),
                  const SizedBox(height: 5),
                  const Text('اتاق اختصاصی بساز، کد را به اشتراک بگذار و برای صدر جدول بجنگ.',
                    style: TextStyle(color: Color(0xFFD0D2E5), fontSize: 12, height: 1.8)),
                  const SizedBox(height: 17),
                  Row(children: [
                    _BattleInfoPill(icon: Icons.people_alt_rounded, text: '۳ تا ۸ بازیکن'),
                    const SizedBox(width: 8),
                    _BattleInfoPill(icon: Icons.quiz_rounded, text: '۱۰ سؤال'),
                    const SizedBox(width: 8),
                    _BattleInfoPill(icon: Icons.timer_rounded, text: '۱۵ ثانیه'),
                  ]),
                ]),
              ]),
            ),
            const SizedBox(height: 22),
            Card(
              color: const Color(0xFF171F35),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: AppTheme.primary.withValues(alpha: .20))),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('ساخت اتاق جدید',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 7),
                    const Text(
                      'ظرفیت اتاق را انتخاب کن. پس از ساخت، کد شش‌کاراکتری را برای دوستانت بفرست.',
                      style: TextStyle(
                          color: AppTheme.textMuted, height: 1.7),
                    ),
                    const SizedBox(height: 18),
                    const Text('ظرفیت بازیکنان',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        for (final capacity in [3, 4, 6, 8])
                          ChoiceChip(
                            label: Text('$capacity نفر'),
                            selected: _capacity == capacity,
                            selectedColor: const Color(0xFF245B58),
                            backgroundColor: const Color(0xFF202A43),
                            labelStyle: TextStyle(
                              color: _capacity == capacity ? const Color(0xFF7CE3C9) : AppTheme.textMuted,
                              fontWeight: FontWeight.w800,
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13),
                              side: BorderSide(color: _capacity == capacity
                                ? const Color(0xFF39D6AE) : const Color(0xFF34405D))),
                            onSelected: busy
                                ? null
                                : (_) => setState(() => _capacity = capacity),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: busy ? null : _createRoom,
                      icon: _creating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_circle_outline_rounded),
                      label: Text(_creating ? 'در حال ساخت اتاق...' : 'ساخت اتاق نبرد'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF168D76),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: const Color(0xFF171F35),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: AppTheme.primary.withValues(alpha: .20))),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('ورود به اتاق با کد',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 7),
                    const Text(
                      'اگر دوستی برایت کد فرستاده، آن را اینجا وارد کن.',
                      style: TextStyle(
                          color: AppTheme.textMuted, height: 1.7),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _roomCodeController,
                      enabled: !busy,
                      textCapitalization: TextCapitalization.characters,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      style: const TextStyle(
                        fontSize: 23,
                        letterSpacing: 7,
                        fontWeight: FontWeight.w900,
                      ),
                      decoration: InputDecoration(
                        hintText: 'ABC234',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF10182B),
                        prefixIcon: const Icon(Icons.key_rounded, color: Color(0xFF39D6AE)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(color: Color(0xFF35415F))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(color: Color(0xFF39D6AE), width: 1.5)),
                      ),
                      onChanged: (value) {
                        final normalized = value.toUpperCase().replaceAll(' ', '');
                        if (normalized != value) {
                          _roomCodeController.value = TextEditingValue(
                            text: normalized,
                            selection: TextSelection.collapsed(
                                offset: normalized.length),
                          );
                        }
                      },
                      onSubmitted: (_) => _joinRoom(),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _joinRoom,
                      icon: _joining
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.login_rounded),
                      label: Text(_joining ? 'در حال ورود...' : 'ورود به اتاق'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF7CE3C9),
                        side: const BorderSide(color: Color(0xFF39D6AE), width: 1.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Card(
                color: Colors.red.withValues(alpha: .10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                'قوانین این حالت: حداقل ۳ و حداکثر ۸ بازیکن، ۱۰ سؤال مشترک، ۱۵ ثانیه برای هر سؤال و رتبه‌بندی نهایی بر اساس امتیاز، پاسخ صحیح و سرعت پاسخ‌گویی.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 11,
                  height: 1.8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

class _BattleInfoPill extends StatelessWidget {
  const _BattleInfoPill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07),
      borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .08))),
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 14, color: const Color(0xFF7CE3C9)),
      const SizedBox(width: 5),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 9, color: Color(0xFFE0E5F0), fontWeight: FontWeight.w700))),
    ]),
  ));
}
