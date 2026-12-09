import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, kept out of git (see android/.gitignore). Without key.properties the
// release APK is left unsigned, which is what F-Droid expects: it builds and signs it itself.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val hasReleaseKey = keyProperties.getProperty("storeFile") != null

android {
    namespace = "io.github.abhishek764.askmedi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.abhishek764.askmedi"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // From pubspec.yaml `version: name+code`.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // F-Droid and reproducible builds: no Google dependency-info blob in the APK.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    // Store the Flutter engine and app libraries compressed: the APK downloads at about half
    // the size (they are most of it), and Android unpacks them once at install.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else null
            // R8: strip unused code and resources, so the app installs smaller and loads less.
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}

// GitHub releases (signed here with key.properties) give every APK of a version, universal and
// per-CPU alike, one versionCode: 10000 + build * 10. It is above every earlier code (the
// universal 1.0.2 was 3, its per-CPU APKs 1003, 2003 and 4003), so any APK installs over any
// older one whichever the phone had. F-Droid builds have no key file and keep Flutter's
// 1000/2000/4000 numbering, which their recipe expects. Runs after Flutter's own onVariants.
if (hasReleaseKey) {
    val sharedVersionCode = 10000 + flutter.versionCode * 10
    androidComponents {
        onVariants { variant ->
            variant.outputs.forEach { it.versionCode.set(sharedVersionCode) }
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
