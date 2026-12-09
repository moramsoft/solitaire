# BigType Solitaire (`BigType: Large Print Solitaire`)

Senior-focused, large-print Klondike Solitaire built with Flutter for Android and iOS (`com.peonylabs.bigtypesolitaire`).

- **Home Screen Label:** `BigType`
- **Store Title:** `BigType: Large Print Solitaire`
- **Core Highlights:** Oversized high-contrast cards, guaranteed-winnable solver & Smart Rewind, 5 deck styles, 8 card backs, 50 quests, and a 6-lesson interactive tutorial.

## Release Build Pipeline

All release artifacts automatically follow `<applicationId>-v<versionName>+<versionCode>.<ext>` (for example `com.peonylabs.bigtypesolitaire-v1.0.0+1.aab`).

### Local Release Builds
```bash
./scripts/build_release.sh aab              # Run analyze/tests, build & verify signed AAB -> dist/
./scripts/build_release.sh apk              # Build & verify signed APK -> dist/
./scripts/build_release.sh aab --bump-build # Increment +N build number in pubspec.yaml first
```

- Gradle hooks in `android/app/build.gradle.kts` keep `app-release.aab` / `app-release.apk` compatibility for Flutter tooling while always outputting the versioned filename and pruning stale versioned files.
- `scripts/build_release.sh` enforces `android/key.properties`, blocks debug-signed release artifacts, verifies certificates, and writes artifacts + `.sha256` checksums into `dist/`.

### GitHub Actions CI & Releases
- `.github/workflows/ci.yml`: Runs `flutter analyze` and `flutter test` on pushes to `main` and pull requests.
- `.github/workflows/release_android.yml`: Runs `./scripts/build_release.sh` on manual dispatch or `v*` tags using repository secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`).

## Google Play API Automation

Store listings (copy, icon, feature graphic, and 5 promo screenshots for `en-US` & `ko-KR`) and signed `.aab` uploads are managed via `google.androidpublisher` v3 under `scripts/playstore/`:

```bash
npm --prefix scripts/playstore install                 # First-time setup
npm --prefix scripts/playstore run listing:dry         # Validate copy limits & asset files
npm --prefix scripts/playstore run listing             # Upload text & graphics via API
npm --prefix scripts/playstore run deploy:internal     # Build + upload AAB to Internal Testing draft
```

- Resolves service account credentials from `GOOGLE_PLAY_KEY_FILE`, `~/.android/moramsoft-play-service-account.json`, or repo-root `play-service-account.json` (excluded from Git).
