# Keep only Flutter engine JNI bridge entrypoints; rely on AndroidX Media3's own
# minimal consumer ProGuard rules so R8 optimizes, shrinks, and obfuscates Media3
# and app code well past Google Play's 25% DEX optimization requirement.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-dontwarn io.flutter.embedding.**
