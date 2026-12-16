plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.coldice.xushi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Core library desugaring: required by
        // flutter_local_notifications for scheduled notifications
        // on older Android versions.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.coldice.xushi"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Size budget (<20 MB, target ~10 MB): arm64-v8a only.
        // The user's device and virtually all modern phones are
        // arm64; shipping armeabi-v7a + x86_64 native libraries
        // tripled the APK (~54 MB universal). abiFilters also
        // guards a plain `flutter build apk --release` (no
        // --target-platform flag) from silently going universal.
        // versionCode is untouched (unlike --split-per-abi).
        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    packaging {
        jniLibs {
            // Compress native libraries inside the APK instead of
            // storing them page-aligned uncompressed (legacy
            // packaging; installer extracts them,
            // extractNativeLibs=true). Proven route: arm64 +
            // compressed libs took 1.0.1 from 53.9 MB to 9.28 MiB
            // (CI apk-arm64 #4), 16 KB page compatible.
            useLegacyPackaging = true
        }
        resources {
            // Drop dependency metadata files that serve no runtime
            // purpose.
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
            excludes += "/META-INF/DEPENDENCIES"
            excludes += "/META-INF/*.version"
        }
    }

    buildTypes {
        release {
            // CI release workflow patches this line to the release
            // signing config (fail-closed, fingerprint pinned). Keep
            // exactly one debug signingConfig line for its assertion.
            signingConfig = signingConfigs.getByName("debug")
            // R8 code shrinking + resource shrinking, in-repo so
            // every release build is small without CI sed patches.
            // (CI's legacy sed may re-add isMinifyEnabled /
            // proguardFiles after the signingConfig line; duplicate
            // assignment and duplicate rule files are harmless.)
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
