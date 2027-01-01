import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Download at build time only. Keep the weights out of Git and pin the exact
// exports whose tensor layouts PlateScanner uses.
val plateModels = mapOf(
    "open-image-models/releases/download/assets/yolo-v9-t-512-license-plates-end2end.onnx" to
        "746fdd358ec110418775d7c9d8d07910d48b1a21471f92bf4421f6510d6daade",
    "fast-plate-ocr/releases/download/arg-plates/cct_s_v2_global.onnx" to
        "384bbbd2cea3ef54761d3df70822ef3a349ee1a112aeafddbe0e3ba06bc6e47b",
)
val modelAssets = layout.buildDirectory.dir("generated/plateAssets")
val preparePlateModels by tasks.registering {
    inputs.property("models", plateModels)
    outputs.dir(modelAssets)
    val offline = gradle.startParameter.isOffline
    doLast {
        val directory = modelAssets.get().dir("models").asFile
        directory.mkdirs()
        fun sha256(bytes: ByteArray) = MessageDigest.getInstance("SHA-256")
            .digest(bytes).joinToString("") { "%02x".format(it) }
        for ((path, expected) in plateModels) {
            val file = directory.resolve(path.substringAfterLast('/'))
            if (file.isFile && sha256(file.readBytes()) == expected) continue
            check(!offline) { "Missing or invalid ${file.name}. Build once without --offline." }
            val connection = URI("https://github.com/ankandrew/$path").toURL().openConnection()
            connection.connectTimeout = 15000
            connection.readTimeout = 60000
            val bytes = connection.getInputStream().use { it.readBytes() }
            check(sha256(bytes) == expected) { "SHA-256 mismatch for ${file.name}" }
            file.writeBytes(bytes)
        }
    }
}

tasks.named("preBuild") { dependsOn(preparePlateModels) }

android {
    namespace = "com.plateexplorer.plate_explorer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    sourceSets.getByName("main").assets.srcDir(modelAssets.get().asFile)

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.plateexplorer.plate_explorer"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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

dependencies {
    val cameraX = "1.6.2"
    implementation("androidx.camera:camera-camera2:$cameraX")
    implementation("androidx.camera:camera-lifecycle:$cameraX")
    implementation("androidx.camera:camera-view:$cameraX")
    // Bundle the Latin text model so all engines work offline on first use.
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.28.0")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("junit:junit:4.13.2")
}
