import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: const Color(0xFF0B0D17),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF38E8FF).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF38E8FF).withValues(alpha: 0.4)),
            ),
            child: const Text(
              'My Music Player is a 100% offline, ad-free local MP3 and WAV player. '
              'We do not collect, transmit, sell, or share any personal data or audio files.',
              style: TextStyle(color: Colors.white, fontSize: 15, height: 1.45, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 18),
          _section(
            'App & Developer Entity',
            'App Name: My Music Player\n'
            'Package Name: com.appruloft.music_player\n'
            'Developer / Entity: Sandeep Dutta (AppRuLoft)\n'
            'Last Updated: December 28, 2026',
          ),
          _section(
            'Data Access, Collection, Use & Sharing',
            '• Local audio files (.mp3 & .wav) are read strictly on-device for playback.\n'
            '• Personal or sensitive data collected: None.\n'
            '• No INTERNET permission, zero ads, and zero third-party trackers.',
          ),
          _section(
            'Data Security, Retention & Deletion',
            'No data is stored on any external server. Favorite track IDs and manually imported URIs '
            'stay strictly in Android’s sandboxed SharedPreferences. Clear storage via '
            'Settings → Apps → My Music Player → Storage & cache → Clear storage, or uninstall the app.',
          ),
          _section(
            'Public Privacy Policy URL & Contact',
            'Web URL: https://sandeepmaxpayne.github.io/music-player/\n'
            'Contact Email: dutta15developer@gmail.com\n'
            'Location: India',
          ),
        ],
      ),
    );
  }

  Widget _section(String title, String body) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF141828),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFFFF6B57), fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(body, style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 14.5, height: 1.5)),
          ],
        ),
      );
}
