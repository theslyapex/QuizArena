// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend/supabase_config.dart';
import '../features/auth/presentation/auth_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/auth/presentation/reset_password_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    if (!SupabaseConfig.isConfigured) {
      return const _BackendNotConfiguredScreen();
    }

    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final event = snapshot.data?.event;
        if (event == AuthChangeEvent.passwordRecovery) return const ResetPasswordScreen();
        final session = snapshot.data?.session ?? client.auth.currentSession;
        if (session != null) return _AccountStatusGate(key: ValueKey(session.user.id), child: const HomeScreen());
        return const AuthScreen();
      },
    );
  }
}


class _AccountStatusGate extends StatefulWidget {
  const _AccountStatusGate({super.key, required this.child});
  final Widget child;
  @override
  State<_AccountStatusGate> createState() => _AccountStatusGateState();
}

class _AccountStatusGateState extends State<_AccountStatusGate> {
  Timer? _timer;
  bool _checked = false;
  Map<String, dynamic>? _restriction;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 35), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final result = await Supabase.instance.client.rpc('get_my_account_suspension');
      if (!mounted) return;
      final data = Map<String, dynamic>.from(result as Map);
      setState(() {
        _restriction = data['active'] == true ? data : null;
        _checked = true;
      });
    } catch (_) {
      if (mounted && !_checked) setState(() => _checked = true);
    }
  }

  String _fa(Object? value) {
    const latin = '0123456789', persian = '۰۱۲۳۴۵۶۷۸۹';
    return (value?.toString() ?? '').split('').map((c) {
      final index = latin.indexOf(c);
      return index < 0 ? c : persian[index];
    }).join();
  }

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'نامشخص';
    return '${_fa(date.year)}/${_fa(date.month.toString().padLeft(2, '0'))}/${_fa(date.day.toString().padLeft(2, '0'))}  ${_fa(date.hour.toString().padLeft(2, '0'))}:${_fa(date.minute.toString().padLeft(2, '0'))}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final restriction = _restriction;
    if (restriction == null) return widget.child;
    final permanent = restriction['is_permanent'] == true;
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 92, height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFB94E4E).withValues(alpha: .13),
                    border: Border.all(color: const Color(0xFFFF8B72).withValues(alpha: .5)),
                  ),
                  child: const Icon(Icons.gpp_bad_rounded, size: 48, color: Color(0xFFFF8B72)),
                ),
                const SizedBox(height: 22),
                const Text('دسترسی حساب محدود شده است',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Text(permanent
                    ? 'دسترسی این حساب به‌صورت دائم مسدود شده است.'
                    : 'دسترسی این حساب تا زمان مشخص‌شده مسدود است.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, height: 1.8)),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF202A40),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('دلیل محدودیت', style: TextStyle(color: Colors.white54, fontSize: 11)),
                    const SizedBox(height: 6),
                    Text(restriction['reason']?.toString() ?? 'نقض قوانین برنامه',
                      style: const TextStyle(height: 1.7)),
                    if (!permanent) ...[
                      const SizedBox(height: 12),
                      const Text('پایان محدودیت', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      const SizedBox(height: 6),
                      Text(_date(restriction['ends_at']),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ]),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () => Supabase.instance.client.auth.signOut(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('خروج از حساب'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackendNotConfiguredScreen extends StatelessWidget {
  const _BackendNotConfiguredScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'اتصال به سرور بازی هنوز پیکربندی نشده است. آدرس پروژه و کلید عمومی Supabase را هنگام اجرای برنامه تنظیم کن.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.8),
          ),
        ),
      ),
    );
  }
}
