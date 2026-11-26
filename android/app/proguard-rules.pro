
# =====================================================
# FINPLAN - PROGUARD RULES
# =====================================================

# Fix ML Kit component initialization
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}

-keep,allowshrinking interface com.google.firebase.components.ComponentRegistrar

# Google ML Kit
-keep class com.google.mlkit.** { *; }

# ML Kit internal classes
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_bundled_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }

# Flutter ML Kit plugins
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_commons.** { *; }

# Optional language recognizers
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
