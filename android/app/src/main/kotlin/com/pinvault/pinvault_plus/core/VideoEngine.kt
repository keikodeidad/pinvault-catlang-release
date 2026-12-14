package com.pinvault.pinvault_plus.core

import android.content.Context
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale

/**
 * Puente con yt-dlp (youtubedl-android).
 *
 * Se usa para videos HLS de Pinterest (los pines de video solo exponen .m3u8)
 * y queda listo para TikTok, X/Twitter y YouTube en la siguiente fase.
 */
object VideoEngine {

    private val initMutex = Mutex()
    private val runMutex = Mutex()

    @Volatile
    private var initialized = false

    @Volatile
    private var ffmpegReady = false

    @Volatile
    var lastError: String? = null
        private set

    val isReady: Boolean get() = initialized

    suspend fun ensureInitialized(context: Context, onStatus: (String) -> Unit = {}) {
        if (initialized) return
        initMutex.withLock {
            if (initialized) return
            withContext(Dispatchers.IO) {
                val app = context.applicationContext
                onStatus("Preparando el motor de video (solo la primera vez)…")
                if (!initOnce(app)) {
                    // Extracción a medias o motor corrupto: borramos la carpeta
                    // y reintentamos una vez.
                    onStatus("Reparando el motor de video…")
                    runCatching { engineDir(app).deleteRecursively() }
                    if (!initOnce(app)) {
                        throw PinvaultException(
                            "No pude iniciar yt-dlp: ${lastError ?: "error desconocido"}",
                        )
                    }
                }
                try {
                    FFmpeg.getInstance().init(app)
                    ffmpegReady = true
                } catch (e: Throwable) {
                    android.util.Log.e("VideoEngine", "FFmpeg init failed", e)
                    // yt-dlp puede descargar HLS sin FFmpeg, pero el MP4 puede
                    // quedar en formato TS. Lo dejamos intentar igualmente.
                    ffmpegReady = false
                    lastError = "FFmpeg no disponible: ${describe(e)}"
                }
            }
        }
    }

    private fun initOnce(app: Context): Boolean {
        return try {
            YoutubeDL.getInstance().init(app)
            initialized = true
            true
        } catch (e: Throwable) {
            android.util.Log.e("VideoEngine", "YoutubeDL init failed", e)
            lastError = describe(e)
            false
        }
    }

    private fun engineDir(context: Context): File =
        File(context.noBackupFilesDir, "youtubedl-android")

    private fun describe(e: Throwable): String {
        val causeMsg = e.cause?.message?.takeIf { it.isNotBlank() }
        val msg = e.message?.takeIf { it.isNotBlank() } ?: e.toString()
        return if (causeMsg != null && causeMsg != msg) "$msg (cause: $causeMsg)" else msg
    }

    /** Versión de yt-dlp empaquetada/actualizada, para mostrarla en Ajustes. */
    fun version(context: Context): String? =
        runCatching { YoutubeDL.getInstance().version(context.applicationContext) }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }

    /**
     * Descarga una URL (normalmente .m3u8) y devuelve el archivo resultante.
     * yt-dlp decide la extensión final; puede ser mp4, mkv o webm.
     */
    suspend fun download(
        context: Context,
        url: String,
        workDir: File,
        baseName: String,
        processId: String? = null,
        onProgress: (Float, String) -> Unit = { _, _ -> },
        onStatus: (String) -> Unit = {},
    ): File = runMutex.withLock {
        ensureInitialized(context, onStatus)
        withContext(Dispatchers.IO) {
            if (!workDir.exists() && !workDir.mkdirs()) {
                throw PinvaultException("No pude crear la carpeta temporal de video.")
            }
            val safeBase = baseName.replace(Regex("""[^\w.\-]"""), "_").take(80)
            val outputTemplate = File(workDir, "$safeBase.%(ext)s").absolutePath
            val request = YoutubeDLRequest(url).apply {
                addOption("--no-playlist")
                addOption("--no-warnings")
                addOption("--no-mtime")
                addOption("--restrict-filenames")
                addOption("--merge-output-format", "mp4")
                addOption("-f", "bestvideo*+bestaudio/best")
                addOption("-o", outputTemplate)
            }

            try {
                YoutubeDL.getInstance().execute(request, processId) { progress, _, line ->
                    val pct = if (progress.isFinite() && progress > 0f) {
                        progress.coerceIn(0f, 100f)
                    } else {
                        -1f
                    }
                    onProgress(pct, line?.trim().orEmpty())
                }
            } catch (e: Throwable) {
                throw PinvaultException("yt-dlp falló: ${e.message ?: "error desconocido"}")
            }

            val candidates = workDir.listFiles { file ->
                file.isFile &&
                    file.name.startsWith("$safeBase.") &&
                    !file.name.endsWith(".part") &&
                    !file.name.endsWith(".ytdl") &&
                    !file.name.endsWith(".temp")
            }?.sortedByDescending { it.length() }.orEmpty()

            val result = candidates.firstOrNull()
                ?: throw PinvaultException("yt-dlp terminó pero no encuentro el video descargado.")
            if (result.length() <= 0L) {
                throw PinvaultException("El video descargado quedó vacío.")
            }
            result
        }
    }

    fun videoExtension(file: File): String {
        return file.extension.lowercase(Locale.ROOT).ifBlank { "mp4" }
    }

    fun cancel(processId: String) {
        runCatching { YoutubeDL.getInstance().destroyProcessById(processId) }
    }
}
