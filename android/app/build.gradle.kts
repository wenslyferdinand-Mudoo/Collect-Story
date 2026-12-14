import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val signingProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.isFile) propertiesFile.inputStream().use { load(it) }
}

fun signingValue(propertyName: String, environmentName: String): String? =
    signingProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }
        ?: System.getenv(environmentName)?.takeIf { it.isNotBlank() }

val releaseStoreFilePath = signingValue("storeFile", "ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "ANDROID_STORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD")
val releaseKeystoreFile = releaseStoreFilePath?.let { rootProject.file(it) }
val releaseSigningConfigured = releaseKeystoreFile?.isFile == true &&
    !releaseStorePassword.isNullOrBlank() &&
    !releaseKeyAlias.isNullOrBlank() &&
    !releaseKeyPassword.isNullOrBlank()

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    group = "verification"
    description = "Requires an explicit upload key for release builds."
    doLast {
        if (!releaseSigningConfigured) {
            throw GradleException(
                "Release signing is not configured. Create android/key.properties or provide " +
                    "ANDROID_KEYSTORE_PATH, ANDROID_STORE_PASSWORD, ANDROID_KEY_ALIAS and " +
                    "ANDROID_KEY_PASSWORD. Debug signing is never used for release."
            )
        }
    }
}

android {
    namespace = "com.wensly.collectstory"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.wensly.collectstory"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseKeystoreFile ?: rootProject.file("missing-release-keystore.jks")
            storePassword = releaseStorePassword.orEmpty()
            keyAlias = releaseKeyAlias.orEmpty()
            keyPassword = releaseKeyPassword.orEmpty()
        }
    }

    flavorDimensions += "diagnostic"
    productFlavors {
        create("deviceDiagnostic") {
            dimension = "diagnostic"
            // Isolated, non-release diagnostic variant; no production behavior changes.
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }

        // Smoke-only diagnostic variant. The dedicated environment switch is
        // read only for this variant; the distributable release stays minified.
        create("smoke") {
            initWith(getByName("release"))
            signingConfig = signingConfigs.getByName("release")
            val disableDiagnosticMinify =
                System.getenv("COLLECT_STORY_DIAGNOSTIC_NO_MINIFY") == "true"
            isMinifyEnabled = !disableDiagnosticMinify
            isShrinkResources = !disableDiagnosticMinify
        }
    }
}

tasks.configureEach {
    if (name == "validateSigningRelease" || name == "assembleRelease" || name == "bundleRelease" || name == "assembleSmoke") {
        dependsOn(validateReleaseSigning)
    }
}

dependencies {
    implementation(platform("com.google.firebase:firebase-bom:34.12.0"))
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-firestore")
}

flutter { source = "../.." }
