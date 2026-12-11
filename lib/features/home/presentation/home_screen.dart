import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('میدان رقابت'),
            SizedBox(height: 2),
            Text(
              'آماده‌ای دانشت رو محک بزنی؟',
              style: TextStyle(
                color: AppTheme.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'اعلان‌ها',
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          IconButton(
            tooltip: 'خروج از حساب',
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
            },
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _WalletStrip(),
            const SizedBox(height: 28),
            Text(
              'یک مسابقه شروع کن',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 14),
            const _ModeTile(
              icon: Icons.bolt_rounded,
              title: 'دوئل سریع',
              subtitle: 'رقابت یک‌به‌یک، همین حالا',
              color: AppTheme.primary,
            ),
            const SizedBox(height: 12),
            const _ModeTile(
              icon: Icons.groups_rounded,
              title: 'نبرد گروهی',
              subtitle: 'با چند بازیکن وارد میدان شو',
              color: Color(0xFF16A78A),
            ),
            const SizedBox(height: 12),
            const _ModeTile(
              icon: Icons.hourglass_bottom_rounded,
              title: 'چالش غیرهم‌زمان',
              subtitle: 'هر زمان فرصت داشتی پاسخ بده',
              color: Color(0xFFE59B3D),
            ),
            const SizedBox(height: 28),
            Text(
              'به‌زودی در میدان',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_outlined,
                        color: AppTheme.accent, size: 30),
                    SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'رتبه‌بندی فصل، مأموریت‌ها و رقابت با دوستان در مسیر توسعه قرار دارند.',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          height: 1.7,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletStrip extends StatelessWidget {
  const _WalletStrip();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(
          child: _WalletItem(
            icon: Icons.monetization_on_rounded,
            label: 'سکه',
            value: '۰',
            color: AppTheme.accent,
          ),
        ),
        SizedBox(width: 12),
        Expanded(
          child: _WalletItem(
            icon: Icons.diamond_rounded,
            label: 'الماس',
            value: '۰',
            color: Color(0xFF63C9F2),
          ),
        ),
      ],
    );
  }
}

class _WalletItem extends StatelessWidget {
  const _WalletItem({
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
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: AppTheme.textMuted)),
                Text(value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    )),
              ],
            ),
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
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {},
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
