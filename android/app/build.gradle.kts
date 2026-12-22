import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.vinhbui.vios"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.vinhbui.vios"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release signing: android/key.properties (local) or ANDROID_* env vars (CI).
    // storeFile in key.properties is relative to android/app.
    val keyProps = Properties().apply {
        val f = rootProject.file("key.properties")
        if (f.exists()) FileInputStream(f).use { load(it) }
    }
    fun signingValue(prop: String, env: String): String? =
        keyProps.getProperty(prop) ?: System.getenv(env)
    val releaseStore = signingValue("storeFile", "ANDROID_KEYSTORE_PATH")
    val hasReleaseKey = releaseStore != null

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                fun required(prop: String, env: String): String =
                    signingValue(prop, env)
                        ?: throw GradleException("Release signing: set $prop in key.properties or $env.")
                storeFile = file(releaseStore!!)
                storePassword = required("storePassword", "ANDROID_KEYSTORE_PASSWORD")
                keyAlias = required("keyAlias", "ANDROID_KEY_ALIAS")
                keyPassword = required("keyPassword", "ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // No release key available: fall back to debug so `flutter run --release` works.
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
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
