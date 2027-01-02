import com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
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

    kotlin {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_17)
        }
    }

    defaultConfig {
        applicationId = "com.wensly.collectstory"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Honour Flutter's -Ptarget-platform flag for native libs too: the CI
        // single-ABI diagnostic builds must not ship other archs' libflutter.so.
        // The Flutter Gradle plugin pre-populates abiFilters with every ABI, so
        // the filter must be replaced, not appended to.
        when (project.findProperty("target-platform") as? String) {
            "android-arm" -> "armeabi-v7a"
            "android-arm64" -> "arm64-v8a"
            "android-x86" -> "x86"
            "android-x64" -> "x86_64"
            else -> null
        }?.let { abi -> ndk { abiFilters.clear(); abiFilters += abi } }
    }

    signingConfigs {
        create("release") {
            storeFile = releaseKeystoreFile ?: rootProject.file("missing-release-keystore.jks")
            storePassword = releaseStorePassword.orEmpty()
            keyAlias = releaseKeyAlias.orEmpty()
            keyPassword = releaseKeyPassword.orEmpty()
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
            // Release/AOT Flutter mode, with R8 disabled only for diagnostics.
            initWith(getByName("release"))
            isDebuggable = false
            signingConfig = signingConfigs.getByName("debug")
            val disableDiagnosticMinify =
                System.getenv("COLLECT_STORY_DIAGNOSTIC_NO_MINIFY") == "true"
            isMinifyEnabled = !disableDiagnosticMinify
            isShrinkResources = !disableDiagnosticMinify
        }

        // Impeller-off arm64 diagnostic: same release/AOT configuration as
        // diagnosticOn; only src/diagnostic/AndroidManifest.xml disables Impeller.
        create("diagnostic") {
            initWith(getByName("release"))
            isDebuggable = false
            isJniDebuggable = false
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }

        // Matched Impeller-on control APK; no manifest override is applied.
        create("diagnosticOn") {
            initWith(getByName("release"))
            isDebuggable = false
            isJniDebuggable = false
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // Generate Crashlytics' required build identity for all variants. Mapping
    // and native symbols remain private until a separate release approval.
    buildTypes.configureEach {
        configure<CrashlyticsExtension> {
            mappingFileUploadEnabled = false
            nativeSymbolUploadEnabled = false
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

tasks.register("printAndroidDiagnosticConfig") {
    doLast {
        val smoke = android.buildTypes.getByName("smoke")
        val diagnosticOff = android.buildTypes.getByName("diagnostic")
        val diagnosticOn = android.buildTypes.getByName("diagnosticOn")
        println("ANDROID_COMPILE_SDK=${android.compileSdk}")
        println("ANDROID_MIN_SDK=${android.defaultConfig.minSdk}")
        println("ANDROID_TARGET_SDK=${android.defaultConfig.targetSdk}")
        println("ANDROID_NDK_VERSION=${android.ndkVersion}")
        println("ANDROID_SMOKE_DEBUGGABLE=${smoke.isDebuggable}")
        println("ANDROID_SMOKE_FLUTTER_MODE=${if (smoke.isDebuggable) "debug" else "release"}")
        println("ANDROID_DIAGNOSTIC_OFF_DEBUGGABLE=${diagnosticOff.isDebuggable}")
        println("ANDROID_DIAGNOSTIC_OFF_FLUTTER_MODE=${if (diagnosticOff.isDebuggable) "debug" else "release"}")
        println("ANDROID_DIAGNOSTIC_ON_DEBUGGABLE=${diagnosticOn.isDebuggable}")
        println("ANDROID_DIAGNOSTIC_ON_FLUTTER_MODE=${if (diagnosticOn.isDebuggable) "debug" else "release"}")
        println("ANDROID_DIAGNOSTIC_OFF_MINIFY=${diagnosticOff.isMinifyEnabled}")
        println("ANDROID_DIAGNOSTIC_OFF_SHRINK_RESOURCES=${diagnosticOff.isShrinkResources}")
        println("ANDROID_DIAGNOSTIC_ON_MINIFY=${diagnosticOn.isMinifyEnabled}")
        println("ANDROID_DIAGNOSTIC_ON_SHRINK_RESOURCES=${diagnosticOn.isShrinkResources}")
        println("ANDROID_TARGET_PLATFORM=${project.findProperty("target-platform")}")
        println("ANDROID_ABI_FILTERS=${android.defaultConfig.ndk.abiFilters}")
    }
}
