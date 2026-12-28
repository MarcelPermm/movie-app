package online.monkeyapp.movie_app

import android.content.Context
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Only prepares signed APK resources. No command, URL or destination is accepted here. */
internal object OfflineTools {
    private val worker = Executors.newSingleThreadExecutor()

    fun prepare(context: Context, needMuxer: Boolean, result: MethodChannel.Result) {
        worker.execute {
            try {
                val base = File(context.noBackupFilesDir, "youtubedl-android")
                val archive = File(base, "yt-dlp/yt-dlp")
                // The wrapper only installs a missing script. Refresh it on APK
                // updates and after an interrupted first initialization.
                val installed = context.getSharedPreferences("offline-tools", Context.MODE_PRIVATE)
                val apk = File(context.applicationInfo.sourceDir).lastModified()
                if (installed.getLong("archive", -1) != apk && archive.exists()) {
                    check(archive.delete())
                }
                YoutubeDL.init(context)
                check(archive.length() > 0)
                installed.edit().putLong("archive", apk).apply()
                if (needMuxer) FFmpeg.init(context)
                val bin = File(context.applicationInfo.nativeLibraryDir)
                check(File(bin, if (needMuxer) "libffmpeg.so" else "libpython.so").canExecute())
                result.success(mapOf(
                    "bin" to bin.absolutePath,
                    "archive" to archive.absolutePath,
                    "python" to File(base, "packages/python/usr").absolutePath,
                    "ffmpeg" to File(base, "packages/ffmpeg/usr").absolutePath,
                    "cache" to context.cacheDir.absolutePath
                ))
            } catch (_: Exception) {
                result.error("tools", "Could not prepare offline video tools", null)
            } catch (_: LinkageError) {
                result.error("tools", "Incompatible offline video tools", null)
            }
        }
    }
}
