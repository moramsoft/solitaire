import java.io.FileInputStream
import java.util.Properties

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

android {
    namespace = "com.peonylabs.bigtypesolitaire"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.peonylabs.bigtypesolitaire"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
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
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

val releaseBundleAppId = android.defaultConfig.applicationId ?: "app"
val releaseBundleVersionName = android.defaultConfig.versionName ?: "0.0.0"
val releaseBundleVersionCode = android.defaultConfig.versionCode ?: 1
val releaseBaseArtifactName =
    "$releaseBundleAppId-v$releaseBundleVersionName+$releaseBundleVersionCode"
val releaseBundleDir = layout.buildDirectory.dir("outputs/bundle/release")
val releaseGradleApkDir = layout.buildDirectory.dir("outputs/apk/release")

tasks.matching { it.name == "bundleRelease" }.configureEach {
    doLast {
        val outDir = releaseBundleDir.get().asFile
        outDir.listFiles { file ->
            file.name.startsWith("$releaseBundleAppId-v") && file.name.endsWith(".aab")
        }?.forEach { it.delete() }

        val sourceAab = outDir.resolve("app-release.aab")
        if (sourceAab.exists()) {
            val namedAab = outDir.resolve("$releaseBaseArtifactName.aab")
            sourceAab.copyTo(namedAab, overwrite = true)
            println("Named release AAB: ${namedAab.absolutePath}")
        }
    }
}

tasks.matching { it.name == "assembleRelease" }.configureEach {
    doLast {
        val outDir = releaseGradleApkDir.get().asFile
        outDir.listFiles { file ->
            file.name.startsWith("$releaseBundleAppId-v") && file.name.endsWith(".apk")
        }?.forEach { it.delete() }

        val fatApk = outDir.resolve("app-release.apk")
        if (fatApk.exists()) {
            val namedApk = outDir.resolve("$releaseBaseArtifactName.apk")
            fatApk.copyTo(namedApk, overwrite = true)
            println("Named release APK: ${namedApk.absolutePath}")
        }

        outDir.listFiles { file ->
            file.name.startsWith("app-") &&
                file.name.endsWith("-release.apk") &&
                file.name != "app-release.apk"
        }?.forEach { splitApk ->
            val abi = splitApk.name.removePrefix("app-").removeSuffix("-release.apk")
            val namedSplit = outDir.resolve("$releaseBaseArtifactName-$abi.apk")
            splitApk.copyTo(namedSplit, overwrite = true)
            println("Named split release APK: ${namedSplit.absolutePath}")
        }
    }
}
