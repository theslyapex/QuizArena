// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();

  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _notice;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _notice = null;
    });

    try {
      if (_isSignUp) {
        final response = await _client.auth.signUp(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text,
          emailRedirectTo: 'quizarena://auth-callback',
          data: {
            'username': _usernameController.text.trim().toLowerCase(),
            'display_name': _displayNameController.text.trim(),
          },
        );

        if (!mounted) return;
        if (response.session == null) {
          setState(() {
            _notice =
                'حساب ساخته شد. برای فعال‌سازی، ایمیل تأیید را بررسی کن و سپس وارد شو.';
          });
        }
      } else {
        await _client.auth.signInWithPassword(
          email: _emailController.text.trim().toLowerCase(),
          password: _passwordController.text,
        );
      }
    } on AuthException catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyAuthError(error.message, statusCode: error.statusCode));
    } catch (error) {
      if (!mounted) return;
      _showMessage(_unexpectedErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@')) {
      _showMessage('ابتدا ایمیل معتبرت را وارد کن.');
      return;
    }

    setState(() {
      _isLoading = true;
      _notice = null;
    });
    try {
      await _client.auth.resetPasswordForEmail(email, redirectTo: 'quizarena://auth-callback/reset-password');
      if (!mounted) return;
      setState(() {
        _notice = 'اگر این ایمیل حساب فعالی داشته باشد، پیام بازیابی برایش ارسال می‌شود.';
      });
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message, statusCode: error.statusCode));
    } catch (error) {
      if (mounted) _showMessage(_unexpectedErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendConfirmation() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@')) { _showMessage('ابتدا ایمیل معتبرت را وارد کن.'); return; }
    setState(() { _isLoading = true; _notice = null; });
    try {
      await _client.auth.resend(type: OtpType.signup, email: email, emailRedirectTo: 'quizarena://auth-callback');
      if (mounted) setState(() => _notice = 'در صورت امکان، ایمیل تأیید دوباره ارسال شد. پوشه هرزنامه را هم بررسی کن.');
    } on AuthException catch (error) { if (mounted) _showMessage(_friendlyAuthError(error.message, statusCode: error.statusCode)); }
    catch (error) { if (mounted) _showMessage(_unexpectedErrorMessage(error)); }
    finally { if (mounted) setState(() => _isLoading = false); }
  }

  String _friendlyAuthError(String message, {String? statusCode}) {
    final value = message.toLowerCase();
    if (value.contains('invalid login credentials') || value.contains('invalid_credentials')) return 'ایمیل یا رمز عبور درست نیست.';
    if (value.contains('user already registered') || value.contains('email_exists')) return 'این ایمیل قبلاً ثبت شده است. وارد حساب شو.';
    if (value.contains('password should be') || value.contains('weak password') || value.contains('weak_password')) return 'رمز عبور ضعیف است. رمز قوی‌تری انتخاب کن.';
    if (value.contains('email not confirmed') || value.contains('email_not_confirmed')) return 'ایمیلت هنوز تأیید نشده است. صندوق ورودی و پوشه هرزنامه را بررسی کن.';
    if (value.contains('rate limit') || value.contains('too many requests') || value.contains('over_request_rate_limit') || value.contains('over_email_send_rate_limit')) return 'درخواست‌های زیادی ارسال شده. چند دقیقه بعد دوباره تلاش کن.';
    if (value.contains('user not found')) return 'برای این ایمیل حسابی پیدا نشد. ابتدا ثبت‌نام کن.';
    if (value.contains('signup is disabled')) return 'ثبت‌نام در حال حاضر غیرفعال است.';
    if (value.contains('email address') && value.contains('invalid')) return 'ساختار ایمیل معتبر نیست.';
    // Do not expose raw server messages, credentials, tokens or internal details.
    if (statusCode != null && statusCode.isNotEmpty) return 'سرور احراز هویت درخواست را نپذیرفت (کد $statusCode). این کد برای بررسی خطا قابل استفاده است.';
    return 'سرور احراز هویت پاسخ قابل‌شناسایی برگرداند. لطفاً دوباره تلاش کن؛ اگر تکرار شد، گزارش خطا را ارسال کن.';
  }

  String _unexpectedErrorMessage(Object error) {
    // Exception type helps distinguish client/transport failures without exposing user data.
    return 'خطای غیرمنتظره در ارتباط با سرویس ورود (${error.runtimeType}). اتصال اینترنت را بررسی و دوباره تلاش کن.';
  }
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'ایمیل معتبر وارد کن.';
    }
    return null;
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';
    if (username.length < 3 || username.length > 24) {
      return 'نام کاربری باید بین ۳ تا ۲۴ نویسه باشد.';
    }
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(username)) {
      return 'فقط حروف انگلیسی، عدد و زیرخط مجاز است.';
    }
    return null;
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: AppTheme.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF27314D)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF27314D)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(Icons.sports_esports_rounded,
                          color: AppTheme.primary, size: 40),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      _isSignUp ? 'به میدان بپیوند' : 'خوش برگشتی',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'برای رقابت، پیشرفت و ثبت رکوردها وارد حساب خودت شو.',
                      style: TextStyle(color: AppTheme.textMuted, height: 1.8),
                    ),
                    const SizedBox(height: 28),
                    if (_isSignUp) ...[
                      TextFormField(
                        controller: _displayNameController,
                        textInputAction: TextInputAction.next,
                        maxLength: 32,
                        decoration: _decoration('نام نمایشی', Icons.badge_outlined),
                        validator: (value) {
                          final name = value?.trim() ?? '';
                          if (name.isEmpty || name.length > 32) {
                            return 'نام نمایشی را وارد کن (حداکثر ۳۲ نویسه).';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _usernameController,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: _decoration('نام کاربری انگلیسی', Icons.alternate_email_rounded),
                        validator: _validateUsername,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: _decoration('ایمیل', Icons.email_outlined),
                      validator: _validateEmail,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: _isSignUp ? TextInputAction.next : TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_isSignUp) _submit();
                      },
                      decoration: _decoration('رمز عبور', Icons.lock_outline_rounded).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                      validator: (value) {
                        final password = value ?? '';
                        if (password.length < 8) return 'رمز عبور باید حداقل ۸ نویسه باشد.';
                        return null;
                      },
                    ),
                    if (_isSignUp) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: _decoration(
                          'تکرار رمز عبور',
                          Icons.lock_reset_rounded,
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'رمز عبور را دوباره وارد کن.';
                          }
                          if (value != _passwordController.text) {
                            return 'رمزهای عبور با هم مطابقت ندارند.';
                          }
                          return null;
                        },
                      ),
                    ],
                    if (!_isSignUp) ...[
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: _isLoading ? null : _sendPasswordReset,
                          child: const Text('رمز عبور را فراموش کرده‌ام'),
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _isLoading ? null : _resendConfirmation,
                          icon: const Icon(Icons.mark_email_unread_outlined, size: 18),
                          label: const Text('ارسال دوباره ایمیل تأیید'),
                        ),
                      ),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A78A).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF16A78A).withValues(alpha: 0.4)),
                        ),
                        child: Text(_notice!, style: const TextStyle(height: 1.7)),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        backgroundColor: AppTheme.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isSignUp ? 'ساخت حساب کاربری' : 'ورود به حساب'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => setState(() {
                                _isSignUp = !_isSignUp;
                                _notice = null;
                              }),
                      child: Text(_isSignUp
                          ? 'قبلاً حساب ساخته‌ای؟ وارد شو'
                          : 'حساب کاربری نداری؟ ثبت‌نام کن'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
