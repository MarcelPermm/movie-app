import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    // Ship all tools in the signed APK. No on-device code downloads or updates.
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
}

// The wrapper contains an older extractor. Override its raw resource with
// the same pinned, architecture-independent release that we test on Windows.
abstract class PrepareExtractor : DefaultTask() {
    @get:OutputDirectory abstract val resources: DirectoryProperty
    @get:Input val version = "2026.12.12"
    @get:Input val sha256 = "64dc23fcd1838b1c085d20b4e60c63add7d8847f93348f58f28dc91ddf9a07cf"

    @TaskAction fun fetch() {
        val file = resources.file("raw/ytdlp").get().asFile
        val source = URI("https://github.com/yt-dlp/yt-dlp/releases/download/$version/yt-dlp")
        val bytes = source.toURL().openConnection().apply {
            connectTimeout = 30000
            readTimeout = 60000
        }.getInputStream().use { it.readBytes() }
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02x".format(it) }
        check(digest == sha256) { "Unexpected yt-dlp archive digest" }
        file.parentFile.mkdirs()
        file.writeBytes(bytes)
    }
}
androidComponents {
    onVariants { variant ->
        val prepare = tasks.register<PrepareExtractor>("prepareExtractor" + variant.name.replaceFirstChar { it.uppercase() })
        variant.sources.res?.addGeneratedSourceDirectory(prepare, PrepareExtractor::resources)
    }
}

android {
    namespace = "online.monkeyapp.movie_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // The wrapper ships compressed runtime data alongside the executables.
            keepDebugSymbols += setOf("**/lib*.zip.so", "**/libpython.so", "**/libffmpeg.so", "**/libffprobe.so")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "online.monkeyapp.movie_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Постоянный ключ подписи — из переменных окружения (на GitHub это
    // секреты, см. .github/workflows/android.yml). Обновление ставится
    // поверх старой версии, только если ключ тот же. Без ключа сборка
    // подписывается отладочным — APK ставится, но обновлять его придётся
    // через удаление.
    val releaseKeystore = System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { file(it).exists() }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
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
