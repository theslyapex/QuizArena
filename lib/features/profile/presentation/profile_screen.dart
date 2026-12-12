// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  Map<String, dynamic>? _profile;
  int _matches = 0;
  int _wins = 0;
  int _draws = 0;
  int _losses = 0;
  int _correctAnswers = 0;
  List<Map<String, dynamic>> _badges = [];
  int _unlockedBadges = 0;
  int _totalBadges = 0;
  bool _loading = true;
  bool _saving = false;
  bool _avatarUploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  String _digits(Object? value) {
    const latin = '0123456789';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '۰').split('').map((char) {
      final index = latin.indexOf(char);
      return index < 0 ? char : persian[index];
    }).join();
  }

  Future<void> _loadProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final profile = await _client
          .from('profiles')
          .select(
            'username, display_name, avatar_path, bio, xp, level, created_at',
          )
          .eq('user_id', user.id)
          .single();
      final matchRows = await _client
          .from('match_players')
          .select('correct_answers, placement, matches!inner(status)')
          .eq('user_id', user.id)
          .eq('matches.status', 'completed');
      var wins = 0;
      var draws = 0;
      var losses = 0;
      var correct = 0;
      var badges = <Map<String, dynamic>>[];
      var unlockedBadges = 0;
      var totalBadges = 0;
      try {
        final badgeResult = await _client.rpc('get_my_badges');
        final badgeData = Map<String, dynamic>.from(badgeResult as Map);
        badges = (badgeData['badges'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        unlockedBadges = (badgeData['unlocked_count'] as num?)?.toInt() ?? 0;
        totalBadges = (badgeData['total_count'] as num?)?.toInt() ?? badges.length;
      } catch (error) {
        debugPrint('Badge overview failed: $error');
      }

      for (final item in matchRows) {
        final row = item;
        final placement = row['placement'] as int?;
        correct += (row['correct_answers'] as num?)?.toInt() ?? 0;
        if (placement == 1) {
          wins++;
        } else if (placement == null) {
          draws++;
        } else if (placement > 1) {
          losses++;
        }
      }

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _matches = matchRows.length;
        _wins = wins;
        _draws = draws;
        _losses = losses;
        _correctAnswers = correct;
        _badges = badges;
        _unlockedBadges = unlockedBadges;
        _totalBadges = totalBadges;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت اطلاعات پروفایل انجام نشد. دوباره تلاش کن.';
        _loading = false;
      });
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_avatarUploading || _saving) return;
    final user = _client.auth.currentUser;
    if (user == null) return;

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;

      final extension = image.name.split('.').last.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
      };
      final contentType = mimeTypes[extension];
      if (contentType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('فرمت تصویر باید JPG، PNG یا WebP باشد.')),
        );
        return;
      }

      final bytes = await image.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('حجم تصویر نباید بیشتر از ۲ مگابایت باشد.')),
        );
        return;
      }

      setState(() => _avatarUploading = true);
      final objectPath =
          '${user.id}/${DateTime.now().microsecondsSinceEpoch}.${extension == 'jpeg' ? 'jpg' : extension}';

      await _client.storage.from('avatars').uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              contentType: contentType,
              upsert: false,
            ),
          );

      try {
        final updated = await _client
            .from('profiles')
            .update({'avatar_path': objectPath})
            .eq('user_id', user.id)
            .select(
              'username, display_name, avatar_path, bio, xp, level, created_at',
            )
            .single();

        final previousPath = _profile?['avatar_path']?.toString();
        if (previousPath != null &&
            previousPath.isNotEmpty &&
            !previousPath.startsWith('http') &&
            previousPath.startsWith('${user.id}/')) {
          try {
            await _client.storage.from('avatars').remove([previousPath]);
          } catch (_) {
            // The new avatar is already saved; an old-file cleanup failure
            // must not invalidate the profile update.
          }
        }

        if (!mounted) return;
        setState(() {
          _profile = updated;
          _avatarUploading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تصویر پروفایل به‌روزرسانی شد.')),
        );
      } catch (_) {
        await _client.storage.from('avatars').remove([objectPath]);
        rethrow;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _avatarUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('بارگذاری تصویر انجام نشد. اتصال و دسترسی حساب را بررسی کن.'),
        ),
      );
    }
  }

  Future<void> _editProfile() async {
    final profile = _profile;
    if (profile == null) return;

    final values = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProfileEditDialog(
        initialName: profile['display_name']?.toString() ?? '',
        initialBio: profile['bio']?.toString() ?? '',
      ),
    );

    if (values == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final user = _client.auth.currentUser;
      if (user == null) return;

      final updated = await _client
          .from('profiles')
          .update(values)
          .eq('user_id', user.id)
          .select(
            'username, display_name, avatar_path, bio, xp, level, created_at',
          )
          .single();

      if (!mounted) return;
      setState(() {
        _profile = updated;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('پروفایل با موفقیت به‌روزرسانی شد.')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ذخیره تغییرات انجام نشد. دوباره تلاش کن.'),
        ),
      );
    }
  }

  String _joinedDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'نامشخص';
    return '${_digits(date.year)}/${_digits(date.month.toString().padLeft(2, '0'))}/${_digits(date.day.toString().padLeft(2, '0'))}';
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final avatar = profile?['avatar_path']?.toString();

    return Scaffold(
      appBar: AppBar(
        title: const Text('پروفایل بازیکن'),
        actions: [
          IconButton(
            tooltip: 'بارگذاری مجدد',
            onPressed: _loading ? null : _loadProfile,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _ProfileError(message: _error!, onRetry: _loadProfile)
                : profile == null
                    ? _ProfileError(
                        message: 'پروفایل بازیکن پیدا نشد.',
                        onRetry: _loadProfile,
                      )
                    : RefreshIndicator(
                        onRefresh: _loadProfile,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                          children: [
                            Container(
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topRight,
                                  end: Alignment.bottomLeft,
                                  colors: [
                                    Color(0xFF302B68),
                                    AppTheme.surface,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(
                                  color: AppTheme.primary.withValues(alpha: .5),
                                ),
                              ),
                              child: Column(
                                children: [
                                  GestureDetector(
                                    onTap: _pickAndUploadAvatar,
                                    child: Stack(
                                      children: [
                                        Container(
                                          width: 104,
                                          height: 104,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: AppTheme.accent,
                                              width: 2,
                                            ),
                                          ),
                                          child: ClipOval(
                                            child: avatar == null ||
                                                    avatar.isEmpty
                                                ? _avatarFallback()
                                                : Image.network(
                                                    avatar.startsWith('http')
                                                        ? avatar
                                                        : _client.storage
                                                            .from('avatars')
                                                            .getPublicUrl(avatar),
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, __, ___) =>
                                                        _avatarFallback(),
                                                  ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 0,
                                          right: 0,
                                          child: CircleAvatar(
                                            radius: 17,
                                            backgroundColor: AppTheme.primary,
                                            child: _avatarUploading
                                                ? const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child: CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.camera_alt_rounded,
                                                    size: 17,
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  TextButton.icon(
                                    onPressed: _avatarUploading
                                        ? null
                                        : _pickAndUploadAvatar,
                                    icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                                    label: const Text('تغییر تصویر پروفایل'),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    profile['display_name']?.toString() ??
                                        'بازیکن',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '@${profile['username'] ?? ''}',
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                  if ((profile['bio']?.toString() ?? '')
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      profile['bio'].toString(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppTheme.textMuted,
                                        height: 1.6,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  OutlinedButton.icon(
                                    onPressed: _saving ? null : _editProfile,
                                    icon: _saving
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.edit_rounded),
                                    label: const Text('ویرایش پروفایل'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            _SectionTitle(title: 'پیشرفت بازیکن'),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _MetricCard(
                                    icon: Icons.military_tech_rounded,
                                    label: 'سطح فعلی',
                                    value: _digits(profile['level'] ?? 1),
                                    color: AppTheme.accent,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _MetricCard(
                                    icon: Icons.bolt_rounded,
                                    label: 'امتیاز تجربه',
                                    value: _digits(profile['xp'] ?? 0),
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const _SectionTitle(title: 'نشان‌های افتخار'),
                                Text(
                                  '${_digits(_unlockedBadges)} از ${_digits(_totalBadges)}',
                                  style: const TextStyle(
                                    color: AppTheme.accent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (_badges.isEmpty)
                              const Card(
                                child: Padding(
                                  padding: EdgeInsets.all(18),
                                  child: Text(
                                    'نشان‌ها پس از ثبت پیشرفت در تمرین آزاد اینجا نمایش داده می‌شوند.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: AppTheme.textMuted),
                                  ),
                                ),
                              )
                            else
                              GridView.builder(
                                itemCount: _badges.length,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 9,
                                  crossAxisSpacing: 9,
                                  childAspectRatio: .86,
                                ),
                                itemBuilder: (context, index) {
                                  final badge = _badges[index];
                                  final unlocked = badge['unlocked'] == true;
                                  final color = _badgeColor(badge['rarity']?.toString());
                                  final progress = (badge['progress'] as num?)?.toInt() ?? 0;
                                  final target = (badge['threshold'] as num?)?.toInt() ?? 1;
                                  return _BadgeTile(
                                    title: badge['title']?.toString() ?? 'نشان',
                                    description: badge['description']?.toString() ?? '',
                                    icon: _badgeIcon(badge['icon_key']?.toString()),
                                    color: color,
                                    unlocked: unlocked,
                                    progress: progress,
                                    target: target,
                                  );
                                },
                              ),
                            const SizedBox(height: 20),
                            _SectionTitle(title: 'آمار مسابقات'),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.75,
                              children: [
                                _MetricCard(
                                  icon: Icons.sports_esports_rounded,
                                  label: 'مسابقات تکمیل‌شده',
                                  value: _digits(_matches),
                                  color: const Color(0xFF63C9F2),
                                ),
                                _MetricCard(
                                  icon: Icons.emoji_events_rounded,
                                  label: 'برد',
                                  value: _digits(_wins),
                                  color: AppTheme.accent,
                                ),
                                _MetricCard(
                                  icon: Icons.handshake_rounded,
                                  label: 'مساوی',
                                  value: _digits(_draws),
                                  color: const Color(0xFF63C9F2),
                                ),
                                _MetricCard(
                                  icon: Icons.close_rounded,
                                  label: 'باخت',
                                  value: _digits(_losses),
                                  color: const Color(0xFFE78383),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _MetricCard(
                              icon: Icons.check_circle_outline_rounded,
                              label: 'پاسخ‌های صحیح ثبت‌شده',
                              value: _digits(_correctAnswers),
                              color: const Color(0xFF16A78A),
                            ),
                            const SizedBox(height: 20),
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.gavel_rounded, color: AppTheme.accent),
                                title: const Text('سوابق انضباطی و اعتراض'),
                                subtitle: const Text('مشاهده محدودیت‌های رتبه‌دار و پیگیری درخواست تجدیدنظر'),
                                trailing: const Icon(Icons.chevron_left_rounded),
                                onTap: () => context.push('/discipline'),
                              ),
                            ),
                            const SizedBox(height: 14),
                            _SectionTitle(title: 'اطلاعات حساب'),
                            const SizedBox(height: 10),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    _InfoRow(
                                      label: 'نام کاربری',
                                      value: '@${profile['username'] ?? ''}',
                                    ),
                                    const Divider(height: 22),
                                    _InfoRow(
                                      label: 'تاریخ عضویت (میلادی)',
                                      value: _joinedDate(profile['created_at']),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
      ),
    );
  }

  Color _badgeColor(String? rarity) {
    switch (rarity) {
      case 'legendary':
        return const Color(0xFFFFB84D);
      case 'epic':
        return const Color(0xFFB78CFF);
      case 'rare':
        return const Color(0xFF62C6F2);
      default:
        return AppTheme.accent;
    }
  }

  IconData _badgeIcon(String? key) {
    switch (key) {
      case 'flag': return Icons.flag_rounded;
      case 'fitness': return Icons.fitness_center_rounded;
      case 'workspace_premium': return Icons.workspace_premium_rounded;
      case 'emoji_events': return Icons.emoji_events_rounded;
      case 'school': return Icons.school_rounded;
      case 'psychology': return Icons.psychology_rounded;
      case 'auto_awesome': return Icons.auto_awesome_rounded;
      case 'local_fire_department': return Icons.local_fire_department_rounded;
      case 'category': return Icons.category_rounded;
      default: return Icons.military_tech_rounded;
    }
  }

  Widget _avatarFallback() => Container(
        color: AppTheme.primary.withValues(alpha: .2),
        alignment: Alignment.center,
        child: const Icon(
          Icons.person_rounded,
          size: 52,
          color: AppTheme.textPrimary,
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
      );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(19),
      gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
        colors: [color.withValues(alpha: .13), AppTheme.surface]),
      border: Border.all(color: color.withValues(alpha: .24)),
    ),
    child: Row(children: [
      Container(width: 42, height: 42, decoration: BoxDecoration(
        color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: color, size: 23)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, height: 1.4)),
        const SizedBox(height: 5),
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.unlocked,
    required this.progress,
    required this.target,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final bool unlocked;
  final int progress;
  final int target;

  @override
  Widget build(BuildContext context) {
    final double ratio = target <= 0 ? 0.0 : (progress / target).clamp(0.0, 1.0).toDouble();
    return Tooltip(
      message: description,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          color: unlocked ? color.withValues(alpha: .12) : AppTheme.surface,
          border: Border.all(
            color: color.withValues(alpha: unlocked ? .55 : .18),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: unlocked ? .2 : .08),
              ),
              child: Icon(
                unlocked ? icon : Icons.lock_rounded,
                color: unlocked ? color : AppTheme.textMuted,
                size: 23,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.3,
                fontWeight: FontWeight.bold,
                color: unlocked ? AppTheme.textPrimary : AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            if (unlocked)
              Text('آزاد شده', style: TextStyle(fontSize: 9, color: color))
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 4,
                  backgroundColor: color.withValues(alpha: .12),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$progress از $target',
                style: const TextStyle(fontSize: 9, color: AppTheme.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppTheme.textMuted),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      );
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 42),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onRetry,
                child: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      );
}


class _ProfileEditDialog extends StatefulWidget {
  const _ProfileEditDialog({
    required this.initialName,
    required this.initialBio,
  });

  final String initialName;
  final String initialBio;

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _bioController = TextEditingController(text: widget.initialBio);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    final bio = _bioController.text.trim();
    if (name.isEmpty || name.length > 32 || bio.length > 160) return;
    Navigator.of(context).pop({
      'display_name': name,
      'bio': bio,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ویرایش پروفایل'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: 'نام نمایشی',
              hintText: 'نامی که دیگران می‌بینند',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bioController,
            maxLength: 160,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'درباره من',
              hintText: 'چند کلمه درباره خودت بنویس',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: _save,
        child: const Text('ذخیره تغییرات'),
      ),
    ],
  );
}
