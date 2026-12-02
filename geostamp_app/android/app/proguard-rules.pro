# Preserve Flutter engine and plugin reflection entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Preserve Media3 Transformer / Effect reflection & GlEffects
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
