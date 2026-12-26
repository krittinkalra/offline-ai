plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.writecream.offlineai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.writecream.offlineai"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = 10
        versionName = "3.1"

        ndk {
            // Exclude armeabi-v7a: current llama.cpp Android build path
            // fails on 32-bit ARM with FP16 SIMD intrinsics.
            abiFilters.clear()
            abiFilters += listOf("arm64-v8a", "x86_64")
        }

            externalNativeBuild {
                cmake {
                    // Enforce native ABIs for CMake itself (not only APK packaging).
                    abiFilters += listOf("arm64-v8a", "x86_64")
                    // Align ELF load segments to 16 KB for Android 15+ compatibility.
                    arguments += "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON"
                }
            }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
        }
    }

    // Native libraries are extracted on install (was extractNativeLibs="true"
    // in the manifest, which AGP 9 no longer accepts).
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Intentionally keep release bundle unsigned so it can be signed externally.
            signingConfig = null
        }
    }
}

flutter {
    source = "../.."
}
