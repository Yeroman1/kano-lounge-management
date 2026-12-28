# Phase 12: Android Release Guide

## 1. App Identity & Signing

- **App Name:** `Kano Lounge` (`client/android/app/src/main/AndroidManifest.xml`)
- **Application ID:** `com.kanolounge.kano_lounge_client` (`client/android/app/build.gradle.kts`)
- **Release Signing:** `client/android/app/build.gradle.kts` loads `client/android/key.properties` if present, and falls back to debug keys only when `key.properties` is absent (for local verification). Never commit `.jks`, `.keystore`, or `key.properties` (all ignored in `.gitignore`).

## 2. Create a Release Keystore (First Time Only)

```powershell
keytool -genkey -v -keystore client/android/kano-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias kano-release
```

Create `client/android/key.properties` (untracked by Git):

```properties
storePassword=<keystore-password>
keyPassword=<key-password>
keyAlias=kano-release
storeFile=../kano-release.jks
```

## 3. Build the Release APK or App Bundle

Pass production `--dart-define` values (never `SUPABASE_SERVICE_ROLE_KEY`):

```powershell
cd client
flutter build apk --release `
  --dart-define=API_BASE_URL=https://api.your-domain.example.com/api/v1 `
  --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your-supabase-anon-key
```

Output APK path: `client/build/app/outputs/flutter-apk/app-release.apk`.

For Google Play distribution, build an App Bundle:

```powershell
flutter build appbundle --release `
  --dart-define=API_BASE_URL=https://api.your-domain.example.com/api/v1 `
  --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=your-supabase-anon-key
```

## 4. Distribution Checklist

1. Verify `flutter analyze` and `flutter test` pass.
2. Install `app-release.apk` on a physical Android device (`adb install build/app/outputs/flutter-apk/app-release.apk`).
3. Confirm login against the production Express API and Supabase Auth, and verify Realtime updates and CSV/PDF report downloads.
