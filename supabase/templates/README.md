# Quiz Arena Auth Email Templates

These are the Persian RTL HTML source templates for Supabase Auth.

- `confirmation.html`: email confirmation
- `recovery.html`: password recovery

Both templates use the Quiz Arena dark navy, violet and gold identity, with inline styles for email-client compatibility. They intentionally use Supabase's `{{ .ConfirmationURL }}` variable so the redirect URI selected by the Flutter app is preserved.

## Supabase Auth settings

In Authentication → URL Configuration, allow:

- Site URL: the production website URL selected for Quiz Arena
- Redirect URL: `quizarena://auth-callback`
- Redirect URL: `quizarena://auth-callback/**`

In Authentication → Email Templates, paste the corresponding file into the Confirm signup and Reset Password templates. Keep the subject in Persian and sender identity as Quiz Arena using the configured custom SMTP sender.

The Flutter app handles the `quizarena://auth-callback` scheme and opens the password reset flow after the `passwordRecovery` auth event. The Android build workflow injects the matching intent filter into the generated Android manifest.
