// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/quiz_arena_app.dart';
import 'app/startup_splash.dart';
import 'core/backend/supabase_config.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: QuizArenaBootstrap()));
}

class QuizArenaBootstrap extends StatefulWidget {
  const QuizArenaBootstrap({super.key});

  @override
  State<QuizArenaBootstrap> createState() => _QuizArenaBootstrapState();
}

class _QuizArenaBootstrapState extends State<QuizArenaBootstrap> {
  late Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = _initializeBackend();
  }

  Future<void> _initializeBackend() async {
    if (!SupabaseConfig.isConfigured) return;
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  }

  void _retry() {
    setState(() => _initialization = _initializeBackend());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quiz Arena',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: StartupSplash(
        child: FutureBuilder<void>(
          future: _initialization,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                backgroundColor: Color(0xFF070A11),
                body: Center(
                  child: CircularProgressIndicator(color: Color(0xFF65C8FF)),
                ),
              );
            }
            if (snapshot.hasError) {
              return Scaffold(
                backgroundColor: const Color(0xFF070A11),
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded,
                            color: Color(0xFFFF8B8B), size: 42),
                        const SizedBox(height: 14),
                        const Text(
                          'اتصال به سرور برقرار نشد.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'اتصال اینترنت را بررسی کن و دوباره تلاش کن.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: AppTheme.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _retry,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('تلاش دوباره'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            return const QuizArenaApp();
          },
        ),
      ),
    );
  }
}
