import java.util.Properties
import java.net.URI
import java.security.MessageDigest
import org.gradle.api.file.RelativePath

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningFile = rootProject.file("key.properties")
val downloaderTools by configurations.creating {
    isTransitive = false
    isCanBeConsumed = false
}
val downloaderDir = layout.buildDirectory.dir("generated/androidDownloader")
val ytDlpVersion = "2026.12.06"
val downloaderAssets = mapOf(
    "yt-dlp-$ytDlpVersion" to Pair(
        "https://github.com/yt-dlp/yt-dlp/releases/download/$ytDlpVersion/yt-dlp",
        "72dc239eb5d7706361f166198753981d5353ef2d44672d0a5034a57ce595b26d",
    ),
    "yt_dlp_ejs-0.9.0-py3-none-any.whl" to Pair(
        "https://files.pythonhosted.org/packages/96/5b/283da7401a1450e3da44781dc95c6877ffb66769094e4cccf2a3f5443a66/yt_dlp_ejs-0.9.0-py3-none-any.whl",
        "26645e3c6ef8cf9fe1ecd99fbbc56c4e2571ee00d0e405bf042b8ceeed55659b",
    ),
)
val prepareDownloaderTools = tasks.register<Sync>("prepareDownloaderTools") {
    from({ downloaderTools.files.map { zipTree(it) } }) {
        include("jni/**/libpython*.so", "jni/**/libqjs.so",
            "jni/**/libffmpeg*.so", "jni/**/libffprobe.so")
        includeEmptyDirs = false
        eachFile { relativePath = RelativePath(true, *relativePath.segments.drop(1).toTypedArray()) }
    }
    into(downloaderDir.map { it.dir("jni") })
}
val prepareYtDlp = tasks.register("prepareYtDlp") {
    inputs.property("assets", downloaderAssets.mapValues { (_, spec) -> spec.toList() })
    val output = downloaderDir.map { it.dir("assets") }
    outputs.dir(output)
    doLast {
        val directory = output.get().asFile.apply { mkdirs() }
        for ((name, spec) in downloaderAssets) {
            val (url, sha256) = spec
            val file = directory.resolve(name)
            fun digest(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
                .joinToString("") { "%02x".format(it) }
            if (file.isFile && digest(file.readBytes()) == sha256) continue
            val connection = URI(url).toURL().openConnection().apply {
                connectTimeout = 30_000
                readTimeout = 60_000
            }
            val bytes = connection.getInputStream().use { it.readBytes() }
            check(digest(bytes) == sha256) { "Android downloader checksum mismatch: $name" }
            file.writeBytes(bytes)
        }
        directory.listFiles()?.filter { it.name !in downloaderAssets }?.forEach {
            check(it.delete()) { "Could not clean obsolete downloader asset ${it.name}" }
        }
    }
}
val releaseSigning = if (releaseSigningFile.exists()) {
    Properties().apply {
        releaseSigningFile.inputStream().use { load(it) }
        val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .filter { getProperty(it).isNullOrBlank() }
        require(missing.isEmpty()) {
            "Missing Android release signing properties in android/key.properties: ${missing.joinToString()}"
        }
    }
} else {
    null
}

android {
    namespace = "com.mediabrah.mediabrah"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    sourceSets.getByName("main").apply {
        jniLibs.srcDir(downloaderDir.get().dir("jni").asFile)
        assets.srcDir(downloaderDir.get().dir("assets").asFile)
    }
    packaging.jniLibs.useLegacyPackaging = true

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.mediabrah.mediabrah"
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

    if (releaseSigning != null) {
        signingConfigs {
            create("release") {
                storeFile = rootProject.file(releaseSigning.getProperty("storeFile"))
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

dependencies {
    // Only the standalone native tools are packaged; no wrapper classes are linked.
    downloaderTools("io.github.junkfood02.youtubedl-android:library:0.18.1@aar")
    downloaderTools("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1@aar")
    implementation("net.lingala.zip4j:zip4j:2.11.6")
    // Use the patched Android native engine without installing FFmpeg Kit on
    // Windows, which runs the separately verified command-line engines.
    implementation("com.antonkarpenko:ffmpeg-kit-audio") {
        version { strictly("2.3.0") } // FFmpeg 8.1.3
    }
}

tasks.named("preBuild") {
    dependsOn(prepareDownloaderTools, prepareYtDlp)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
