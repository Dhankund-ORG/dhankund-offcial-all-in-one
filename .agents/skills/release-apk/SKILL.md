---
name: release-apk
description: Build and ship the Android APK/AAB for the DSA app or the CRM, through GitHub Actions. Use when preparing a Play Store or internal-testing release.
---

# Release APK / AAB

All release builds run in GitHub Actions. Build locally only when the user asks to test an APK on a device.

## DSA app (`com.dhankund.banker`)

| Workflow | Output |
| --- | --- |
| `dsa_android_apk_build.yml` | release APK artifact |
| `dsa_android_aab_build.yml` | Play Store AAB |
| `dsa_android_internal_build.yml` | Internal testing AAB |
| `dsa_ios_build.yml` | unsigned iOS build |

Signing secrets: `DSA_KEYSTORE_BASE64`, `DSA_KEYSTORE_PASSWORD`, `DSA_KEY_ALIAS`, `DSA_KEY_PASSWORD`.
Play upload: `PLAY_STORE_SERVICE_ACCOUNT_JSON`.
Firebase config: `DSA_FIREBASE_ANDROID`, `DSA_FIREBASE_IOS`.

## CRM

| Workflow | Output |
| --- | --- |
| `crm_android_apk_build.yml` | release APK artifact |
| `crm_ios_build.yml` | unsigned iOS build |

Signing secrets: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`.
Firebase config: `CRM_FIREBASE_ANDROID`, `CRM_FIREBASE_IOS`.

## Steps

1. Bump the version in the app's `pubspec.yaml` (`version: x.y.z+build`).
2. Open a PR and wait for `ci_dsa` / `ci_crm` to pass.
3. Merge to `master`. The Android workflows build automatically; iOS can be started with `workflow_dispatch`.
4. Watch the run:

   ```bash
   gh run list --limit 10
   gh run view <run-id> --log
   ```

5. Download the artifact from the run page, or confirm the Play Store internal track upload.

## Local APK (only when asked to test on a device)

```bash
cd "DSA-Banker-flutter app"
flutter build apk --release
```

## Don'ts

- Don't commit a keystore or `key.properties`.
- Don't put signing passwords in `build.gradle.kts`.
- Don't use `AWS_*` secrets; the apps use R2 through the API.
