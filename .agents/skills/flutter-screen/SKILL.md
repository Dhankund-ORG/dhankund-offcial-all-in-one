---
name: flutter-screen
description: Add or change a Flutter screen in the CRM or DSA app, wire it to the shared API, and keep analyze/test green. Use for any UI work in dhankund_crm or DSA-Banker-flutter app.
---

# Flutter screen

## CRM (`dhankund_crm/`)

- Screens: `lib/screens/pages/*.dart`.
- API calls: `lib/api_service.dart` (`ApiService`) — add a method there, never inline `http` in a screen.
- Files: `lib/cloudflare_r2_service.dart`.
- Auth: `lib/auth_service.dart`; the token is held by `ApiClient`.

## DSA app (`DSA-Banker-flutter app/`)

- Screens: `lib/presentation/<area>/*.dart` (`auth`, `b2b_network`, `customer_app`, `partner_app`, `shared`).
- API calls: `lib/services/api_service.dart` (`ApiClient`).
- Files: `lib/services/cloudflare_r2_service.dart`.
- Auth: `lib/services/auth_service.dart`.

## Steps

1. Find the existing pattern for a similar screen and copy its structure (loading, empty, error states).
2. Add the API method to `ApiService` / `ApiClient`:
   - Use `ApiClient.baseUrl` and the shared auth header.
   - Handle non-2xx responses and show a real message, not a silent failure.
3. Build the screen. Keep text in Hindi (Devanagari) where the product is Hindi-facing.
4. Never hardcode the API host — `ApiClient.init()` sets `baseUrl` from `config.env` with the `api.dhankund.com` fallback.
5. Run:

   ```bash
   flutter pub get
   flutter analyze --no-fatal-infos --no-fatal-warnings
   flutter test
   flutter build web --release
   ```

6. Open a PR. CI (`ci_crm.yml` / `ci_dsa.yml`) runs the same checks.

## Don'ts

- Don't call D1, R2, or Firebase directly from Dart.
- Don't log tokens, passwords, MPINs, OTPs, or full phone numbers.
- Don't rename `com.dhankund.banker` or the DSA package without a migration plan.
- Don't add Firebase except `firebase_core` + `firebase_messaging` for FCM.
