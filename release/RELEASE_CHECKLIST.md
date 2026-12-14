# Quiz Arena Release Checklist

## Build identity
- [x] Set Flutter version to 1.0.0+1.
- [x] Define Android application ID as ir.alishams.quiz_arena in the Android build workflow.
- [x] Add Quiz Arena auth deep-link intent filter to generated Android manifest.
- [x] Configure CI to produce a debug APK artifact.
- [x] Configure optional signed release APK generation.
- [x] Configure debug and release APK builds for arm64-v8a only.
- [x] Require signing secrets when a signed release build is requested.
- [ ] Keep one permanent release keystore for public testing, Bazaar submission and all future updates.
- [ ] Add Android signing secrets to GitHub Actions:
  - ANDROID_KEYSTORE_BASE64
  - ANDROID_KEY_ALIAS
  - ANDROID_KEY_PASSWORD
  - ANDROID_STORE_PASSWORD
- [ ] Confirm permanent ownership and secure backup of the release keystore.
- [ ] Choose final versionCode/build number for the first Bazaar submission.

## Authentication
- [x] Add password reset completion screen.
- [x] Handle Supabase passwordRecovery event.
- [x] Request confirmation and recovery links with quizarena://auth-callback redirects.
- [x] Add resend confirmation email action.
- [x] Store branded Persian confirmation and recovery email HTML sources in supabase/templates.
- [ ] Allow quizarena://auth-callback and quizarena://auth-callback/** in Supabase Auth Redirect URLs.
- [ ] Paste and save the HTML templates in Supabase Authentication → Email Templates.
- [ ] Verify custom SMTP sender identity and deliverability.

## Bazaar submission
- [x] Prepare Persian short and full descriptions.
- [x] Prepare version notes.
- [x] Record package ID and base version.
- [ ] Finalize public privacy-policy URL and support contact.
- [ ] Capture real screenshots from the final release build.
- [ ] Prepare final icon and feature graphic.
- [ ] Complete age/content rating and permissions declarations in Bazaar.
- [ ] Upload and review the signed release APK.

## Store and payments
- [x] Add store catalog and product details screens.
- [x] Add store access from home and main menu.
- [ ] Set real product catalog and prices.
- [ ] Complete secure payment verification and idempotent fulfillment before enabling purchase actions.
