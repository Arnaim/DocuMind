import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.documind.documind"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.documind.documind"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            if (System.getenv("DOCUMIND_PREVIEW") == "true") {
                applicationIdSuffix = ".preview"
                versionNameSuffix = "-preview"
            }
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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

 // Decode the approved launcher artwork into Android's generated resources.
 // Kept as base64 source so it is portable through text-only repository tools.
 val launcherSource = rootProject.file("../assets/branding/launcher.webp.b64")
 val brandingResources = layout.buildDirectory.dir("generated/documindBranding/res")
 val generateDocuMindBranding by tasks.registering {
     inputs.file(launcherSource)
     outputs.dir(brandingResources)
     doLast {
         val target = brandingResources.get().file("mipmap-nodpi/documind_launcher.webp").asFile
         target.parentFile.mkdirs()
         target.writeBytes(Base64.getMimeDecoder().decode(launcherSource.readText()))
     }
 }
 android.sourceSets.getByName("main").res.srcDir(brandingResources.get().asFile)
 tasks.configureEach {
     if (name == "preBuild" || (name.startsWith("merge") && name.endsWith("Resources"))) {
         dependsOn(generateDocuMindBranding)
     }
 }
