package com.mediabrah.mediabrah

import android.content.Context
import android.os.Build
import android.system.Os
import net.lingala.zip4j.ZipFile
import java.io.File

internal object AndroidDownloader {
    @Synchronized
    fun prepare(context: Context): Map<String, String> {
        val tools = File(context.applicationInfo.nativeLibraryDir)
        val assets = context.assets.list("").orEmpty()
        val asset = assets.singleOrNull { it.startsWith("yt-dlp-") }
            ?: error("The Android yt-dlp asset is missing.")
        val solver = assets.singleOrNull { it.startsWith("yt_dlp_ejs-") }
            ?: error("The Android YouTube solver asset is missing.")
        val root = File(context.noBackupFilesDir,
            "downloader-0.18.1-${Build.SUPPORTED_ABIS.first()}-$asset-$solver")
        if (!root.exists()) {
            val staging = File(root.parentFile, "${root.name}.staging")
            check(!staging.exists() || staging.deleteRecursively())
            unpack(File(tools, "libpython.zip.so"), File(staging, "python"))
            unpack(File(tools, "libffmpeg.zip.so"), File(staging, "ffmpeg"))
            for (name in listOf(asset, solver)) {
                context.assets.open(name).use { input ->
                    File(staging, name).outputStream().use { input.copyTo(it) }
                }
            }
            check(staging.renameTo(root)) { "Could not install the download runtime." }
        }
        val bin = File(root, "bin").apply { mkdirs() }
        // Package upgrades can place the same runtime in a different native lib directory.
        for (name in listOf("ffmpeg", "ffprobe")) {
            val link = File(bin, name)
            val executable = File(tools, "lib$name.so").path
            if (runCatching { Os.readlink(link.path) }.getOrNull() != executable) {
                link.delete()
                Os.symlink(executable, link.path)
            }
        }
        val pythonHome = File(root, "python/usr")
        return mapOf(
            "python" to File(tools, "libpython.so").absolutePath,
            "script" to File(root, asset).absolutePath,
            "quickjs" to File(tools, "libqjs.so").absolutePath,
            "ffmpeg" to bin.absolutePath,
            "PYTHONHOME" to pythonHome.absolutePath,
            "PYTHONPATH" to File(root, solver).absolutePath,
            "SSL_CERT_FILE" to File(pythonHome, "etc/tls/cert.pem").absolutePath,
            "LD_LIBRARY_PATH" to "${File(pythonHome, "lib")}:${File(root, "ffmpeg/usr/lib")}",
            "PATH" to "${tools.absolutePath}:/system/bin",
            "TMPDIR" to context.cacheDir.absolutePath,
        )
    }

    private fun unpack(archive: File, target: File) {
        target.mkdirs()
        val boundary = target.canonicalPath + File.separator
        ZipFile(archive).use { zip ->
            val links = mutableListOf<Pair<File, String>>()
            for (entry in zip.fileHeaders) {
                val file = File(target, entry.fileName).canonicalFile
                require(file.path.startsWith(boundary)) { "Invalid downloader archive entry." }
                // ZIP stores the Unix file type in the high nibble of byte 3.
                val symlink = (entry.externalFileAttributes[3].toInt() and 0xf0) == 0xa0
                when {
                    entry.isDirectory -> file.mkdirs()
                    symlink -> {
                        val destination = zip.getInputStream(entry).bufferedReader().use { it.readText() }
                        require(!File(destination).isAbsolute &&
                            File(file.parentFile, destination).canonicalPath.startsWith(boundary))
                        links.add(file to destination)
                    }
                    else -> {
                        file.parentFile?.mkdirs()
                        zip.getInputStream(entry).use { input ->
                            file.outputStream().buffered().use { input.copyTo(it) }
                        }
                    }
                }
            }
            for ((link, destination) in links) {
                link.parentFile?.mkdirs()
                Os.symlink(destination, link.path)
            }
        }
    }
}
