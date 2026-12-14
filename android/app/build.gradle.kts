plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.pinvault.pinvault_plus"
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.pinvault.pinvault_plus"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Se firma con debug por ahora para poder instalar el MVP.
            signingConfig = signingConfigs.getByName("debug")
            // R8 rompía Apache Commons Compress (que youtubedl-android usa para
            // descomprimir Python): "class b2 is not a concrete class" al iniciar
            // el motor. Como los binarios nativos dominan el tamaño, desactivamos
            // el minificado para que release se comporte igual que debug.
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // El tamaño lo dominan los binarios de Python/FFmpeg (una copia por
            // ABI). Para un APK solo-arm64 usar:
            //   flutter build apk --release --target-platform android-arm64
        }
    }

    packaging {
        // youtubedl-android extrae Python/FFmpeg desde sus .so empaquetados.
        jniLibs {
            useLegacyPackaging = true
            // libpython.zip.so y libffmpeg.zip.so son ZIP, no ELF: AGP 9 intenta
            // pasarlos por llvm-strip y falla. Los excluimos del strip.
            keepDebugSymbols += setOf(
                "**/libpython.zip.so",
                "**/libffmpeg.zip.so",
            )
        }
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    // yt-dlp empaquetado (Python + FFmpeg) para videos HLS y redes futuras.
    implementation("io.github.junkfood02.youtubedl-android:library:0.17.4")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.17.4")
}

flutter {
    source = "../.."
}
