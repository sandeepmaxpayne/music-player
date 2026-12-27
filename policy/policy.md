# Privacy Policy — My Music Player

**Effective Date:** December 27, 2026
**Package Name:** `com.appruloft.music_player`

## 1. Overview
My Music Player is an offline local audio player designed solely to browse and play `.mp3` and `.wav` files stored on your device.

## 2. Data Collection & Privacy
- **No data collection:** My Music Player does **not** collect, store, transmit, sell, or share any personal information, usage analytics, device identifiers, IP addresses, or audio files.
- **No internet access:** The app does **not** request the `INTERNET` permission and operates 100% offline.
- **No ads or third-party trackers:** The app contains no advertisements, analytics SDKs, or third-party tracking libraries.

## 3. Permissions Used
- **Read Audio (`READ_MEDIA_AUDIO` on Android 13+, `READ_EXTERNAL_STORAGE` on Android 12 and below):** Used strictly on-device to discover and play local `.mp3` and `.wav` audio files.
- **Foreground Media Playback (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`) & Notifications (`POST_NOTIFICATIONS`):** Used strictly to keep your music playing smoothly in the background and show standard media playback controls.
- You may also use Android's system file/folder picker (Storage Access Framework) to select `.mp3` or `.wav` files directly without granting broad media permissions.

## 4. Local Preferences
Favorite track selections and manually imported file URIs are stored exclusively on your device using Android `SharedPreferences` and are removed when you clear app storage or uninstall the app.

## 5. Contact
If you have any questions about this privacy policy, contact us at:
**Email:** `dutta15developer@gmail.com`
