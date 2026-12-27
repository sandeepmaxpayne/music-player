import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'services/audio_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap Flutter decoded bitmap cache to stay well under Play P90 memory limits
  PaintingBinding.instance.imageCache.maximumSize = 80;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 24 << 20; // 24 MB
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MyMusicPlayerApp());
}

class MyMusicPlayerApp extends StatefulWidget {
  const MyMusicPlayerApp({super.key});

  @override
  State<MyMusicPlayerApp> createState() => _MyMusicPlayerAppState();
}

class _MyMusicPlayerAppState extends State<MyMusicPlayerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    AudioBridge.instance.trimArtworkCache(aggressive: true);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      // Free unused UI bitmaps when hidden while Media3 keeps audio playing
      AudioBridge.instance.trimArtworkCache(aggressive: false);
      PaintingBinding.instance.imageCache.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFFF6B57),
      brightness: Brightness.dark,
      surface: const Color(0xFF0B0D17),
      primary: const Color(0xFFFF6B57),
      secondary: const Color(0xFF38E8FF),
      tertiary: const Color(0xFFFFB347),
    );

    return MaterialApp(
      title: 'My Music Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFF0B0D17),
        fontFamily: 'Dosis',
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF141828),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
