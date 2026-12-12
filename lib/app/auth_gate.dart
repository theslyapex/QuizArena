// ignore: deprecated_member_use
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
        if (session != null) return const HomeScreen();
        return const AuthScreen();
      },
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
