# Keep Flutter & AndroidX Media3 classes referenced reflectively
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**
