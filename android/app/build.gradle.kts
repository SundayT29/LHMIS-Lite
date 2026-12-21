plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.lighthouse.lhmis"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.lighthouse.lhmis"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 7.0: needed by the encrypted storage and fingerprint libraries.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The release key lives outside the project (see create-signing-key.ps1); build-release.ps1
    // asks for its password and passes both in here. Without them a release build is signed
    // with the debug key, which is only for testing: phones will not accept it as an update.
    val releaseKey = System.getenv("LHMIS_KEYSTORE")
    val releaseKeyPassword = System.getenv("LHMIS_KEYSTORE_PASSWORD")
    signingConfigs {
        if (releaseKey != null && releaseKeyPassword != null) {
            create("release") {
                storeFile = file(releaseKey)
                storePassword = releaseKeyPassword
                keyAlias = "lhmis"
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
