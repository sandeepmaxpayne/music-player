# My Music Player (`com.appruloft.music_player`)

Modern **Obsidian Studio** offline Android music player rebuilt for **Flutter 3.50 / Dart 3 / Android 16 (API 36)** with **zero third-party native plugin dependencies**, **AndroidX Media3**, and **100% offline local MP3 & WAV playback**.

## Highlights (v2.0.0)
- **Local MP3 & Lossless WAV support** with format filter pills (`All Audio`, `MP3`, `WAV Lossless`)
- **Animated Harmonic Vinyl Visualizer** on the immersive Now Playing screen
- **True background playback & lock-screen controls** via official AndroidX `MediaSessionService` + `ExoPlayer`
- **Scoped Storage + Storage Access Framework (SAF)** — scan device audio (`READ_MEDIA_AUDIO` on API 33+, `READ_EXTERNAL_STORAGE` ≤ API 32) or pick individual files/folders directly
- **Browse & organize:** Instant search, sort (`Title`, `Recently Added`, `Duration`, `WAV First`), `Tracks`, `Folders`, `Artists`, and persistent `Favorites`
- **Studio controls:** Shuffle, repeat (`Off` / `All` / `One`), playback speed (`0.75x`–`2.0x`), sleep timer, queue sheet, and embedded album art extraction
- **100% offline & ad-free:** Zero `INTERNET` permission, zero analytics, zero trackers
- **Future-proof Android build:** Gradle `9.5`, AGP `9.3`, Kotlin `2.4`, `compileSdk = 36`, `targetSdk = 36`, `minSdk = 24`, edge-to-edge UI, predictive back, R8 shrinking, 16 KB page-size compliant

## Build & Sign
```bash
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release
```
To sign a Play Store release, place `android/key.properties` (git-ignored) pointing to your upload keystore. See [policy/policy.md](policy/policy.md) for the privacy policy and `store_assets/` for the 512×512 icon and 1024×500 feature graphic.
