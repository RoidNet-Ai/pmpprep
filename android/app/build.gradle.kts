import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

// A CI release build must carry a complete signing key. Falling back to the debug
// certificate produces an artifact that is either rejected at upload or accepted
// once and pinned to a key that must never sign anything, and nothing downstream
// can tell the difference. Local builds keep the fallback; CI does not.
val signingKeyParts = listOf("storePassword", "keyAlias", "keyPassword", "storeFile")
val missingSigningKeyParts = signingKeyParts.filter { keystoreProperties.getProperty(it).isNullOrBlank() }
val isCiBuild: Boolean = System.getenv("CI") == "true" || System.getenv("GITHUB_ACTIONS") == "true"
val releaseTaskRequested: Boolean =
    gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
if (isCiBuild && releaseTaskRequested) {
    if (!keystorePropertiesFile.exists()) {
        throw GradleException(
            "SIGNING: a CI release build has no signing key. android/key.properties is missing," +
                " so the release would be signed with the debug certificate. Missing: " +
                missingSigningKeyParts.joinToString(", ") +
                ". Set the keystore secrets (storePassword, keyAlias, keyPassword, storeFile) so" +
                " the release workflow writes a complete android/key.properties.",
        )
    }
    if (missingSigningKeyParts.isNotEmpty()) {
        throw GradleException(
            "SIGNING: a CI release build has an incomplete signing key. android/key.properties is" +
                " present and lacks: " + missingSigningKeyParts.joinToString(", ") +
                ". The release would be signed with the debug certificate.",
        )
    }
}

// Use the same resolved ID for the release manifest and its build guard.
// Pinned real pmpprep ID is the fallback; ADMOB_APP_ID_ANDROID may override.
val releaseAdmobAppId = providers.environmentVariable("ADMOB_APP_ID_ANDROID")
    .map { it.trim().ifEmpty { "ca-app-pub-1953373847953177~1231133561" } }
    .orElse("ca-app-pub-1953373847953177~1231133561")

android {
    namespace = "com.roidnet.pmpprep"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    lint {
        checkReleaseBuilds = false
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        manifestPlaceholders["admobAppId"] = "ca-app-pub-1953373847953177~1231133561"
        applicationId = "com.roidnet.pmpprep"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            manifestPlaceholders["admobAppId"] = "ca-app-pub-1953373847953177~1231133561"
        }
        release {
            // Pinned real ID (env may override); the store bundle gate
            // below still refuses anything but a real id.
            manifestPlaceholders["admobAppId"] = releaseAdmobAppId.get()
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Release key comes from CI secrets only; falls back to debug signing for test builds.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Refuse an invalid AdMob ID before processing or packaging a release.
val requireAdmobAppIdForRelease by tasks.registering {
    inputs.property("admobAppId", releaseAdmobAppId)
    doLast {
        val id = inputs.properties.getValue("admobAppId") as String
        if (!id.matches(Regex("ca-app-pub-[0-9]{16}~[0-9]{10}")) ||
            id.startsWith("ca-app-pub-3940256099942544~")
        ) {
            throw GradleException(
                "Release build requires a real AdMob app ID (pinned fallback or ADMOB_APP_ID_ANDROID)."
            )
        }
    }
}

tasks.matching {
    it.name == "bundleRelease"
}.configureEach { dependsOn(requireAdmobAppIdForRelease) }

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
}
