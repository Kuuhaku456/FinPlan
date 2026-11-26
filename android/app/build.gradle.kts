
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// =====================================================
// FINPLAN - ANDROID CONFIGURATION
// =====================================================

android {
    namespace = "com.example.celeng_id"

    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.celeng_id"

        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion

        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Signing untuk pengujian pribadi
            signingConfig = signingConfigs.getByName("debug")

            // R8 optimization
            isMinifyEnabled = true
            isShrinkResources = true

            // ProGuard configuration
            proguardFiles(
                getDefaultProguardFile(
                    "proguard-android-optimize.txt"
                ),
                "proguard-rules.pro"
            )
        }
    }
}

// =====================================================
// KOTLIN CONFIGURATION
// =====================================================

kotlin {
    compilerOptions {
        jvmTarget =
            org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// =====================================================
// FLUTTER CONFIGURATION
// =====================================================

flutter {
    source = "../.."
}

// =====================================================
// GOOGLE ML KIT - OCR DEPENDENCIES
// =====================================================

dependencies {

    // Latin: Indonesia, Inggris, dan lainnya
    implementation("com.google.mlkit:text-recognition:16.0.1")

    // Additional recognition modules
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
}
