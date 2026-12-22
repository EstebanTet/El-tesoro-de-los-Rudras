plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.sebappz.dsnes"
    compileSdk = flutter.compileSdkVersion
    /* One NDK for the app and for the shader library, and one the GitHub runners already have. */
    ndkVersion = "30.0.16248370"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.hihou"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 26: TYPE_APPLICATION_OVERLAY, startForegroundService, Display.mode.
        minSdk = maxOf(26, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // In-app emulator: build bsnes for the same ABIs Flutter ships.
        ndk {
            // App-store builds (-P noUpdater=true) are arm64 only, to stay
            // small; the GitHub APK keeps all three.
            abiFilters += if (project.hasProperty("noUpdater")) listOf(project.findProperty("onlyAbi") as String? ?: "arm64-v8a")
                else listOf("arm64-v8a", "armeabi-v7a", "x86_64")
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.31.5"
        }
    }

    // Builds for app stores (IzzyOnDroid): `-P noUpdater=true` merges a
    // manifest that removes REQUEST_INSTALL_PACKAGES. Pair it with
    // --dart-define=DSNES_NO_UPDATER=true (tool/build_store_apk.sh).
    if (project.hasProperty("noUpdater")) {
        sourceSets.getByName("release").manifest.srcFile("src/noUpdater/AndroidManifest.xml")
        // Plugins still bring their other ABIs: keep one only (-P onlyAbi=x86_64 for an emulator).
        val only = project.findProperty("onlyAbi") as String? ?: "arm64-v8a"
        packaging.jniLibs.excludes += (listOf("arm64-v8a", "armeabi-v7a", "x86_64") - only).map { "lib/$it/**" }
    }

    // A private build with the player's own game inside, never to be shared:
    // `-P ownGame=<folder>`, outside the repository, with the ROM and its patches
    // in a folder called `juego` (see OwnGame.kt).
    (project.findProperty("ownGame") as String?)?.let {
        require(file("$it/juego").isDirectory) { "No hay carpeta juego en $it" }
        sourceSets.getByName("release").assets.srcDir(it)
    }

    // No Google-encrypted dependency list in the APK: app stores outside
    // Google Play can't read it.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    buildTypes {
        debug {
            // Installs next to the released app instead of replacing it.
            applicationIdSuffix = ".dev"
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
    testImplementation("junit:junit:4.13.2")
}
