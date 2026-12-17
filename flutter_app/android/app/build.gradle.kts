import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

gradle.taskGraph.whenReady {
    val isReleaseTask = allTasks.any {
        it.name.contains("Release", ignoreCase = true)
    }
    if (isReleaseTask) {
        if (!keystorePropertiesFile.exists()) {
            throw GradleException(
                "Release signing gagal: file flutter_app/android/key.properties tidak ditemukan. " +
                    "Buat keystore release dan key.properties terlebih dahulu; build tidak diizinkan jatuh ke debug signing."
            )
        }
        val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
        val resolvedStoreFile = file(storeFilePath)
        if (storeFilePath.isEmpty() || !resolvedStoreFile.exists()) {
            throw GradleException(
                "Release signing gagal: file keystore '$storeFilePath' tidak ditemukan."
            )
        }
    }
}

android {
    namespace = "id.cekhelm.mobile"
    compileSdk = maxOf(flutter.compileSdkVersion, 35)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.cekhelm.mobile"
        minSdk = 23
        targetSdk = maxOf(flutter.targetSdkVersion, 35)
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
    implementation("androidx.browser:browser:1.8.0")
}
