import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle Plugin.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

val releaseSigning = Properties()
val releaseSigningFile = rootProject.file("key.properties")
if (releaseSigningFile.isFile) {
    releaseSigningFile.inputStream().use(releaseSigning::load)
}
val requiredReleaseSigningProperties =
    listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val missingReleaseSigningProperties =
    requiredReleaseSigningProperties.filter { releaseSigning.getProperty(it).isNullOrBlank() }
val releaseKeystore = releaseSigning.getProperty("storeFile")?.let { rootProject.file(it) }
val releaseSigningConfigured =
    missingReleaseSigningProperties.isEmpty() && releaseKeystore?.isFile == true
val releaseSigningFailure = when {
    missingReleaseSigningProperties.isNotEmpty() ->
        "Production release signing is not configured. Add the required properties to flutter/android/key.properties."
    else ->
        "The configured production release keystore is unavailable. Check flutter/android/key.properties."
}

android {
    namespace = "com.example.yalla_5roga"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (java.time APIs on older Android).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.yalla_5roga"
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Firebase Android BoM 35 / FlutterFire 5.x require API 24+.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://flutter.dev/to/review-gradle-config)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Only register production signing when the ignored keystore config is complete.
        // Never fall back to the debug signer for the production flavor.
        if (releaseSigningConfigured) {
            create("release") {
                storeFile = releaseKeystore
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    flavorDimensions += "environment"
    productFlavors {
        create("device") {
            dimension = "environment"
            signingConfig = signingConfigs.getByName("debug")
        }
        create("production") {
            dimension = "environment"
            if (releaseSigningConfigured) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    buildTypes {
        release {
            isDebuggable = false
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

tasks.configureEach {
    if (name == "validateSigningProductionRelease" || name == "packageProductionRelease") {
        doFirst {
            check(releaseSigningConfigured) { releaseSigningFailure }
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
    // Exposes the same native SDK used by maplibre_gl 0.27.1 to MapResourceCache.
    implementation("org.maplibre.gl:android-sdk-opengl:13.5.0")
}
