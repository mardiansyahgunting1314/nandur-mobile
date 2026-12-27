import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Build demo (`--dart-define=DEMO=true`) boleh memakai http ke server di Wi-Fi lokal.
// Flutter meneruskan dart-define sebagai daftar base64 dipisah koma.
val dartDefines: List<String> = ((project.findProperty("dart-defines") as String?) ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
val demoBuild = dartDefines.contains("DEMO=true")

// Kunci rilis hanya dari lingkungan. Tidak pernah disimpan di repo, tidak pernah jatuh ke kunci debug.
val keystoreFile: String? = System.getenv("NANDUR_KEYSTORE_FILE")?.takeIf { it.isNotBlank() }
val keystorePassword: String? = System.getenv("NANDUR_KEYSTORE_PASSWORD")?.takeIf { it.isNotEmpty() }
val hasReleaseKey = keystoreFile != null && keystorePassword != null && file(keystoreFile).isFile

android {
    namespace = "id.nandur.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.nandur.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Bawaan: https saja. Debug dan rilis demo menimpanya di bawah.
        manifestPlaceholders["cleartext"] = "false"
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreFile!!)
                storePassword = keystorePassword
                keyAlias = "nandur"
                keyPassword = keystorePassword
            }
        }
    }

    buildTypes {
        debug {
            // http ke komputer sendiri (10.0.2.2 / localhost) saat mengembangkan.
            manifestPlaceholders["cleartext"] = "true"
        }
        release {
            // Rilis biasa: https saja. Rilis demo: http diizinkan, dan aplikasi sendiri
            // menolak http selain ke localhost, 10.0.2.2, dan alamat Wi-Fi lokal (lib/core/config.dart).
            manifestPlaceholders["cleartext"] = if (demoBuild) "true" else "false"
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else null
        }
    }
}

// Rilis tanpa kunci harus gagal dengan pesan jelas, bukan diam-diam memakai kunci debug.
gradle.taskGraph.whenReady {
    val wantsRelease = allTasks.any { it.project == project && it.name.contains("Release") && (it.name.startsWith("package") || it.name.startsWith("assemble") || it.name.startsWith("bundle")) }
    if (wantsRelease && !hasReleaseKey) {
        throw GradleException(
            "NANDUR: build rilis butuh kunci tanda tangan. " +
                "Isi NANDUR_KEYSTORE_FILE (lokasi berkas .jks) dan NANDUR_KEYSTORE_PASSWORD di lingkungan. " +
                "Lihat README bagian \"APK rilis\". Build rilis tidak pernah memakai kunci debug."
        )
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
