// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../store/presentation/premium_profile_frame.dart';
import '../../store/presentation/legendary_vault_icon.dart';
import '../../store/presentation/shams_badge.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _wallet;
  Map<String, dynamic>? _progression;
  String? _profileFrameKey;
  bool _shamsEquipped = false;
  bool _isLoading = true;
  bool _isQuestionAdmin = false;
  String? _error;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'نشست کاربری پیدا نشد. یک بار دوباره وارد حساب شو.';
        });
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _client
            .from('profiles')
            .select('username, display_name, avatar_path, xp, level')
            .eq('user_id', user.id)
            .maybeSingle(),
        _client
            .from('wallets')
            .select('coins, gems')
            .eq('user_id', user.id)
            .maybeSingle(),
      ]);

      Map<String, dynamic>? progression;
      try {
        final value = await _client.rpc('get_progression_overview');
        if (value is Map) progression = Map<String, dynamic>.from(value);
      } catch (_) {
        // The home dashboard remains usable if progression data is temporarily unavailable.
      }

      String? profileFrameKey;
      try {
        final cosmetics = await _client.rpc('get_my_cosmetic_loadout');
        if (cosmetics is Map) {
          profileFrameKey = cosmetics['profile_frame_key']?.toString();
          _shamsEquipped = cosmetics['shams_badge_key']?.toString() == 'badge_shams';
        }
      } catch (_) {
        // Cosmetic loading must not block the home dashboard.
      }

      var isQuestionAdmin = false;
      try {
        final adminAccess = await _client.rpc('has_question_admin_access');
        isQuestionAdmin = adminAccess == true;
      } catch (_) {
        // Admin visibility must never block normal player account loading.
      }
      if (!mounted) return;
      setState(() {
        _profile = results[0];
        _wallet = results[1];
        _progression = progression;
        _profileFrameKey = profileFrameKey;
        _isQuestionAdmin = isQuestionAdmin;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت اطلاعات حساب انجام نشد. اتصال اینترنت را بررسی کن.';
        _isLoading = false;
      });
    }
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

  Future<void> _confirmExit() async {
    if (!mounted) return;
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        backgroundColor: const Color(0xFF171E32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: const Color(0xFFFFC857).withValues(alpha: .38)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFD978), Color(0xFFB87924)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [BoxShadow(color: const Color(0xFFFFC857).withValues(alpha: .2), blurRadius: 24)],
              ),
              child: const Icon(Icons.exit_to_app_rounded, color: Color(0xFF241A35), size: 34),
            ),
            const SizedBox(height: 17),
            const Text('قصد خروج از بازی را داری؟',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 9),
            const Text('مطمئنی می‌خواهی از کوییز آرنا خارج شوی؟',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFB9C2D5), fontSize: 12, height: 1.8)),
            const SizedBox(height: 22),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: const Color(0xFFD8DEEA),
                    side: BorderSide(color: Colors.white.withValues(alpha: .16)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'نه، ادامه می‌دهم',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: const Color(0xFFFFC857),
                    foregroundColor: const Color(0xFF241A35),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'آره، خارج می‌شوم',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (shouldExit == true && mounted) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final wallet = _wallet;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('میدان رقابت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
            SizedBox(height: 2),
            Text('دانشت را به رخ بکش', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'منوی اصلی',
            onPressed: () async {
              await context.push('/menu');
              if (mounted) await _loadAccount();
            },
            icon: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.menu_rounded, size: 23),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _loadAccount,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
            children: [
              if (_isLoading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                _AccountError(message: _error!, onRetry: _loadAccount)
              else if (profile == null || wallet == null)
                _AccountMissing(onRetry: _loadAccount)
              else ...[
                _PlayerCard(
                  displayName: profile['display_name']?.toString() ?? 'بازیکن',
                  username: profile['username']?.toString() ?? '',
                  profileFrameKey: _profileFrameKey,
                  shamsEquipped: _shamsEquipped,
                  avatarUrl: (profile['avatar_path']?.toString().isNotEmpty ?? false)
                      ? (profile['avatar_path'].toString().startsWith('http')
                          ? profile['avatar_path'].toString()
                          : _client.storage.from('avatars').getPublicUrl(profile['avatar_path'].toString()))
                      : null,
                  level: _digits(_progression?['level'] ?? profile['level'] ?? 1),
                  xp: _digits(_progression?['total_xp'] ?? profile['xp'] ?? 0),
                  xpIntoLevel: _safeInt(_progression?['xp_into_level']),
                  xpNeeded: _safeInt(_progression?['xp_needed']),
                  xpRemaining: _safeInt(_progression?['xp_remaining']),
                  progress: _safeDouble(_progression?['progress']),
                  onTap: () async {
                    await context.push('/progression');
                    if (mounted) await _loadAccount();
                  },
                ),
                const SizedBox(height: 12),
                _WalletStrip(coins: _digits(wallet['coins'] ?? 0), gems: _digits(wallet['gems'] ?? 0)),
              ],
              const SizedBox(height: 24),
              _ArenaHero(onTap: () => context.push('/quick-matchmaking')),
              const SizedBox(height: 27),
              const _SectionHeader(title: 'حالت‌های بازی', subtitle: 'رقابتت را به سبک خودت انتخاب کن'),
              const SizedBox(height: 13),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.sports_esports_rounded, title: 'دعوت دوستان', subtitle: 'دوئل اختصاصی', color: const Color(0xFFFFC857), onTap: () => context.push('/social'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.groups_rounded, title: 'نبرد گروهی', subtitle: '۳ تا ۸ بازیکن', color: const Color(0xFF8B5A2B), onTap: () => context.push('/battle'))),
              ]),
              const SizedBox(height: 11),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.hourglass_bottom_rounded, title: 'چالش هم‌زمان‌نشده', subtitle: 'هر زمان که خواستی', color: const Color(0xFF22C55E), onTap: () => context.push('/async-challenges'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.menu_book_rounded, title: 'تمرین آزاد', subtitle: 'بدون ریسک رتبه', color: const Color(0xFF63C9F2), onTap: () => context.push('/free-practice'))),
              ]),
              const SizedBox(height: 11),
              Row(children: [
                Expanded(child: _GameModeCard(icon: Icons.emoji_events_rounded, title: 'فصل و لیگ', subtitle: 'جدول قهرمانان', color: const Color(0xFFB69CFF), onTap: () => context.push('/season-league'))),
                const SizedBox(width: 11),
                Expanded(child: _GameModeCard(icon: Icons.storefront_rounded, title: 'فروشگاه', subtitle: 'سکه و آیتم ویژه', color: const Color(0xFFEF4444), onTap: () => context.push('/store'))),
              ]),
              const SizedBox(height: 22),
              const _SectionHeader(
                title: 'خزانه ظاهرهای افسانه‌ای',
                subtitle: 'ظاهرهای کمیاب و جلوه‌های ویژه برای متمایز شدن در میدان رقابت',
              ),
              const SizedBox(height: 12),
              _LegendaryVaultCard(onTap: () => context.push('/legendary-vault')),
              const SizedBox(height: 26),
              const _SectionHeader(
                title: 'کلن‌ها و رقابت تیمی',
                subtitle: 'تیمت را بساز، عضوگیری کن و برای افتخار کلن بجنگ',
              ),
              const SizedBox(height: 12),
              _ClanAccessCard(onTap: () => context.push('/clans')),
              const SizedBox(height: 18),
              _ModeTile(
                icon: Icons.history_rounded,
                title: 'تاریخچه بازی',
                subtitle: 'نتایج دوئل‌ها، نبردهای گروهی، چالش‌ها و تمرین‌ها',
                color: const Color(0xFFFFC857),
                onTap: () => context.push('/game-history'),
              ),
              const SizedBox(height: 26),
              const _SectionHeader(title: 'مأموریت و پیشرفت', subtitle: 'هر روز بازی کن، جایزه بگیر'),
              const SizedBox(height: 12),
              _ModeTile(
                icon: Icons.task_alt_rounded,
                title: 'مأموریت‌ها و دستاوردها',
                subtitle: 'پاداش روزانه، چالش‌های هفتگی و افتخارات دائمی',
                color: const Color(0xFFB69CFF),
                onTap: () => context.push('/missions'),
              ),
              const SizedBox(height: 10),
              _ModeTile(
                icon: Icons.military_tech_rounded,
                title: 'سطح و پیشرفت بازیکن',
                subtitle: 'XP، ارتقای سطح، جوایز و تاریخچه پیشرفت',
                color: const Color(0xFFFFC857),
                onTap: () => context.push('/progression'),
              ),
              if (_isQuestionAdmin) ...[
                const SizedBox(height: 26),
                const _SectionHeader(title: 'ابزارهای مدیریت', subtitle: 'ویژه مدیران بانک سؤال'),
                const SizedBox(height: 12),
                _ModeTile(
                  icon: Icons.quiz_rounded,
                  title: 'مدیریت و انتشار سؤال‌ها',
                  subtitle: 'پیش‌نویس‌ها، بازبینی، انتشار و ویرایش',
                  color: AppTheme.accent,
                  onTap: () => context.push('/admin/questions'),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}



class _LegendaryVaultCard extends StatelessWidget {
  const _LegendaryVaultCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(23),
      child: Ink(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF49316F), Color(0xFF292344), Color(0xFF171D32)],
          ),
          border: Border.all(color: const Color(0xFFFFD166).withValues(alpha: .55)),
          boxShadow: [
            BoxShadow(color: const Color(0xFFB87924).withValues(alpha: .16), blurRadius: 22, offset: const Offset(0, 8)),
          ],
        ),
        child: Row(children: [
          const LegendaryVaultIcon(size: 60),
          const SizedBox(width: 14),
          const Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('خزانه ظاهرهای افسانه‌ای', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
              SizedBox(height: 5),
              Text('قاب‌های پروفایل، جلوه‌های چت و افکت‌های ورود کمیاب', maxLines: 2,
                style: TextStyle(fontSize: 10, height: 1.6, color: Color(0xFFE0D6F1))),
              SizedBox(height: 8),
              Row(children: [
                Icon(Icons.workspace_premium_rounded, size: 13, color: Color(0xFFFFD166)),
                SizedBox(width: 5),
                Text('ظاهرهای خاص و ارزشمند', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFFFD166))),
              ]),
            ],
          )),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_left_rounded, color: Color(0xFFFFD166), size: 22),
        ]),
      ),
    ),
  );
}

class _ClanAccessCard extends StatelessWidget {
  const _ClanAccessCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Ink(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF30265F), Color(0xFF19233F), Color(0xFF111A2D)],
              ),
              border: Border.all(color: const Color(0xFF8F7BFF).withValues(alpha: .48)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF755CE8).withValues(alpha: .14),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFD978), Color(0xFFB88BFF), Color(0xFF7058D8)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF9C7BFF).withValues(alpha: .3),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.shield_rounded, color: Color(0xFF17162D), size: 31),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ورود به دنیای کلن‌ها',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'کشف کلن‌ها، ساخت تیم، رقابت رودررو و قهرمانی تیمی',
                        maxLines: 2,
                        style: TextStyle(fontSize: 10, height: 1.5, color: Color(0xFFD0CBEA)),
                      ),
                      SizedBox(height: 9),
                      Row(
                        children: [
                          Icon(Icons.groups_rounded, size: 13, color: Color(0xFFFFD978)),
                          SizedBox(width: 5),
                          Text('اتحاد  •  رقابت  •  افتخار', style: TextStyle(
                            fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFFFD978))),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFFE2D9FF), size: 17),
              ],
            ),
          ),
        ),
      );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
      ])),
      Container(width: 34, height: 3, decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        gradient: const LinearGradient(colors: [AppTheme.primary, AppTheme.accent]),
      )),
    ],
  );
}

class _ArenaHero extends StatelessWidget {
  const _ArenaHero({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(28),
      child: Ink(
        height: 202,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF604BD0), Color(0xFF302A78), Color(0xFF171D39)],
          ),
          border: Border.all(color: const Color(0xFF9B8CFF).withValues(alpha: .48)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6754D8).withValues(alpha: .24),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -48,
              top: -72,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: .07), width: 24),
                ),
              ),
            ),
            Positioned(
              left: 18,
              bottom: -50,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.accent.withValues(alpha: .055),
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 34,
              child: Transform.rotate(
                angle: -.12,
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: 112,
                  color: AppTheme.accent.withValues(alpha: .20),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 17, 19, 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: AppTheme.accent.withValues(alpha: .28)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, color: AppTheme.accent, size: 14),
                            SizedBox(width: 5),
                            Text(
                              'میدان رقابت',
                              style: TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        '۱ در برابر ۱',
                        style: TextStyle(color: Color(0xFFD8D3FF), fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const Text(
                    'قهرمان بعدی تویی؟',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'وارد مسابقه شو، دانش خودت را ثابت کن و در لیگ بالا برو.',
                    maxLines: 2,
                    style: TextStyle(color: Color(0xFFE0DDFB), fontSize: 11, height: 1.5),
                  ),
                  const SizedBox(height: 13),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          borderRadius: BorderRadius.circular(13),
                          boxShadow: [
                            BoxShadow(color: AppTheme.accent.withValues(alpha: .22), blurRadius: 12, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('پیدا کردن حریف', style: TextStyle(color: Color(0xFF29203D), fontWeight: FontWeight.w900, fontSize: 11)),
                            SizedBox(width: 7),
                            Icon(Icons.arrow_back_rounded, color: Color(0xFF29203D), size: 16),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.sports_esports_rounded, color: Color(0xFFC9C2FF), size: 19),
                      const SizedBox(width: 5),
                      const Text('مسابقه رتبه‌دار', style: TextStyle(color: Color(0xFFC9C2FF), fontSize: 10)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _GameModeCard extends StatelessWidget {
  const _GameModeCard({required this.icon, required this.title, required this.subtitle, required this.color, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        constraints: const BoxConstraints(minHeight: 126),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .22)),
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
            colors: [color.withValues(alpha: .10), AppTheme.surface]),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(
            color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 24)),
          const SizedBox(height: 12),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
          const SizedBox(height: 3),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        ]),
      ),
    ),
  );
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({
    required this.displayName, required this.username, required this.avatarUrl,
    required this.profileFrameKey,
    required this.shamsEquipped,
    required this.level, required this.xp, required this.xpIntoLevel,
    required this.xpNeeded, required this.xpRemaining, required this.progress,
    required this.onTap,
  });
  final String displayName, username, level, xp;
  final int xpIntoLevel, xpNeeded, xpRemaining;
  final double progress;
  final String? avatarUrl;
  final String? profileFrameKey;
  final bool shamsEquipped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [Color(0xFF39346F), Color(0xFF202744), Color(0xFF171E35)]),
      border: Border.all(color: const Color(0xFF8A78FF).withValues(alpha: .38)),
      boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: .12), blurRadius: 22, offset: const Offset(0, 8))],
    ),
    child: Row(children: [
      PremiumProfileFrame(
        frameKey: profileFrameKey,
        size: 70,
        child: avatarUrl == null
          ? const ColoredBox(color: Color(0xFF35365F), child: Icon(Icons.person_rounded, color: Colors.white, size: 32))
          : Image.network(
              avatarUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(
                color: Color(0xFF35365F),
                child: Icon(Icons.person_rounded, color: Colors.white, size: 32),
              ),
            ),
      ),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: ShamsName(name:displayName,equipped:shamsEquipped, maxLines:1, overflow:TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.accent.withValues(alpha: .35))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.military_tech_rounded, color: AppTheme.accent, size: 14),
              const SizedBox(width: 4),
              Text('سطح $level', style: const TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w900)),
            ])),
        ]),
        const SizedBox(height: 3),
        Text('@$username', style: const TextStyle(color: Color(0xFFB5B8D2), fontSize: 11)),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.stars_rounded, color: AppTheme.accent, size: 15),
          const SizedBox(width: 5),
          Text('$xp XP', style: const TextStyle(color: Color(0xFFE0DDF9), fontSize: 11, fontWeight: FontWeight.w800)),
          const Spacer(),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('مشاهده پیشرفت', style: TextStyle(color: AppTheme.accent, fontSize: 10, fontWeight: FontWeight.w800)),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_back_ios_new_rounded, color: AppTheme.accent, size: 10),
                ],
              ),
            ),
          ),
        ]),
        if (xpNeeded > 0) ...[
          const SizedBox(height: 9),
          Row(children: [
            const Text('پیشرفت سطح بعدی', style: TextStyle(color: Color(0xFFBFC1DD), fontSize: 9, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${_formatDigits(xpIntoLevel)} / ${_formatDigits(xpNeeded)}',
              style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 9, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress.clamp(0, 1)),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 7,
                backgroundColor: Colors.white.withValues(alpha: .10),
                valueColor: const AlwaysStoppedAnimation(Color(0xFFFFC96B)),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text('تا ارتقا ${_formatDigits(xpRemaining)} XP باقی مانده',
            style: const TextStyle(color: Color(0xFFBFC1DD), fontSize: 9)),
        ],
      ])),
    ]),
  );
}

int _safeInt(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double _safeDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String _formatDigits(Object? value) {
  const latin = '0123456789';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  return (value?.toString() ?? '۰').split('').map((char) {
    final index = latin.indexOf(char);
    return index < 0 ? char : persian[index];
  }).join();
}

class _WalletStrip extends StatelessWidget {
  const _WalletStrip({required this.coins, required this.gems});
  final String coins, gems;

  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: _WalletItem(icon: Icons.monetization_on_rounded, label: 'سکه', value: coins, color: AppTheme.accent)),
    const SizedBox(width: 10),
    Expanded(child: _WalletItem(icon: Icons.diamond_rounded, label: 'الماس', value: gems, color: const Color(0xFF63C9F2))),
  ]);
}

class _WalletItem extends StatelessWidget {
  const _WalletItem({required this.icon, required this.label, required this.value, required this.color});
  final IconData icon;
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: color.withValues(alpha: .22)),
    ),
    child: Row(children: [
      Container(width: 35, height: 35, decoration: BoxDecoration(
        color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, color: color, size: 20)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 10)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}

class _AccountError extends StatelessWidget {
  const _AccountError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _AccountNotice(
      icon: Icons.cloud_off_rounded,
      message: message,
      actionLabel: 'تلاش دوباره',
      onAction: onRetry,
    );
  }
}

class _AccountMissing extends StatelessWidget {
  const _AccountMissing({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _AccountNotice(
      icon: Icons.person_search_rounded,
      message: 'اطلاعات حساب هنوز آماده نیست. یک بار دیگر دریافتش کن.',
      actionLabel: 'بارگذاری مجدد',
      onAction: onRetry,
    );
  }
}

class _AccountNotice extends StatelessWidget {
  const _AccountNotice({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(icon, color: AppTheme.textMuted, size: 30),
            const SizedBox(height: 10),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppTheme.textMuted, height: 1.7)),
            TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        )),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
