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
 * Se usa para videos HLS de Pinterest, para resolver/descargar YouTube y queda
 * listo para TikTok y X/Twitter en la siguiente fase.
 */
object VideoEngine {

    /**
     * Versión de yt-dlp que viaja dentro del APK (res/raw/ytdlp).
     *
     * La 2024.09.27 que traía youtubedl-android 0.17.4 ya no resuelve YouTube
     * ("Please sign in" en todos los clientes). Esta versión sí lo hace.
     */
    const val BUNDLED_YTDLP_VERSION = "2026.12.12"

    private const val PREFS = "pinvault"
    private const val PREF_BUNDLED = "ytdlpBundledVersion"
    private const val PREF_USER = "ytdlpUserVersion"

    private val initMutex = Mutex()
    private val runMutex = Mutex()
    private val metadataMutex = Mutex()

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
                prepareBundled(app)
                onStatus("Preparando el motor de video (solo la primera vez)…")
                if (!initOnce(app)) {
                    // Extracción a medias o motor corrupto: borramos la carpeta
                    // y reintentamos una vez.
                    onStatus("Reparando el motor de video…")
                    runCatching { engineDir(app).deleteRecursively() }
                    prepareBundled(app, force = true)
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

    /**
     * La librería solo copia res/raw/ytdlp si el binario no existe. Al subir
     * de versión tenemos que borrar el binario viejo para que se extraiga el
     * nuevo. Si el usuario ya actualizó yt-dlp desde Ajustes, respetamos su
     * versión (salvo que coincida con la empaquetada).
     */
    private fun prepareBundled(app: Context, force: Boolean = false) {
        val prefs = app.getSharedPreferences(PREFS, 0)
        val marker = prefs.getString(PREF_BUNDLED, null)
        if (!force && marker == BUNDLED_YTDLP_VERSION) return
        val userVersion = prefs.getString(PREF_USER, null)
        if (force || userVersion.isNullOrBlank() || userVersion == BUNDLED_YTDLP_VERSION) {
            runCatching { File(engineDir(app), "yt-dlp").deleteRecursively() }
        }
        prefs.edit().putString(PREF_BUNDLED, BUNDLED_YTDLP_VERSION).apply()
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
    fun version(context: Context): String? {
        val installed = runCatching {
            YoutubeDL.getInstance().version(context.applicationContext)
        }.getOrNull()?.takeIf { it.isNotBlank() }
        return installed ?: BUNDLED_YTDLP_VERSION
    }

    /**
     * Ejecuta yt-dlp -J y devuelve el JSON del video. Se usa para construir la
     * vista previa y la lista dinámica de calidades antes de descargar.
     *
     * @param youtubeClient Cliente de YouTube a usar ("web", "visionos", "tv", ...).
     *                      `null` deja que yt-dlp elija el cliente por defecto
     *                      (visionos cuando no hay runtime JS, que es el que mejor
     *                      funciona en youtubedl-android sin PO tokens).
     * @param cookiesFile Archivo Netscape cookies.txt con la sesión del usuario.
     */
    suspend fun metadata(
        context: Context,
        url: String,
        onStatus: (String) -> Unit = {},
        processId: String? = null,
        youtubeClient: String? = null,
        cookiesFile: File? = null,
    ): String = metadataMutex.withLock {
        ensureInitialized(context, onStatus)
        withContext(Dispatchers.IO) {
            val request = YoutubeDLRequest(url).apply {
                addOption("--dump-single-json")
                addOption("--no-warnings")
                addOption("--no-playlist")
                addOption("--no-mtime")
                if (!youtubeClient.isNullOrBlank()) {
                    addOption("--extractor-args", "youtube:player_client=$youtubeClient")
                }
                if (cookiesFile != null && cookiesFile.exists() && cookiesFile.length() > 0L) {
                    addOption("--cookies", cookiesFile.absolutePath)
                }
            }
            try {
                val response = YoutubeDL.getInstance().execute(request, processId) { _, _, line ->
                    val text = line?.trim().orEmpty()
                    if (text.isNotEmpty() && !text.startsWith("[")) {
                        onStatus(text.take(90))
                    }
                }
                if (response.exitCode != 0) {
                    throw PinvaultException(
                        response.err.lineSequence()
                            .map { it.removePrefix("ERROR: ").trim() }
                            .firstOrNull { it.isNotBlank() }
                            ?: "yt-dlp no pudo leer el video.",
                    )
                }
                response.out.takeIf { it.isNotBlank() }
                    ?: throw PinvaultException("yt-dlp no devolvió información del video.")
            } catch (e: PinvaultException) {
                throw e
            } catch (e: Throwable) {
                throw PinvaultException("yt-dlp no pudo leer el video: ${describe(e)}")
            }
        }
    }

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
    ): File = executeDownload(
        context = context,
        url = url,
        workDir = workDir,
        baseName = baseName,
        processId = processId,
        onProgress = onProgress,
        onStatus = onStatus,
    ) {
        addOption("--merge-output-format", "mp4")
        addOption("-f", "bestvideo*+bestaudio/best")
    }

    /**
     * Descarga YouTube con la calidad exacta elegida por el usuario.
     *
     * - Video: usa el formatId resuelto (así funciona también en Shorts
     *   verticales, donde la altura real es 1920 pero la etiqueta es 1080p).
     * - Audio: `best` conserva la pista original; un formatId concreto baja
     *   esa pista; mp3Bitrate > 0 convierte a MP3 con FFmpeg.
     *
     * @param youtubeClient Cliente de YouTube a usar ("web", "visionos", "tv", ...).
     *                      `null` usa el cliente por defecto de yt-dlp.
     * @param cookiesFile Archivo Netscape cookies.txt con la sesión del usuario.
     */
    suspend fun downloadYouTube(
        context: Context,
        url: String,
        workDir: File,
        baseName: String,
        mode: String,
        height: Int,
        formatId: String?,
        audioFormatId: String?,
        mp3Bitrate: Int,
        processId: String? = null,
        onProgress: (Float, String) -> Unit = { _, _ -> },
        onStatus: (String) -> Unit = {},
        youtubeClient: String? = null,
        cookiesFile: File? = null,
        muxedOnly: Boolean = false,
        audioSource: String? = null,
    ): File = executeDownload(
        context = context,
        url = url,
        workDir = workDir,
        baseName = baseName,
        processId = processId,
        onProgress = onProgress,
        onStatus = onStatus,
        youtubeClient = youtubeClient,
        cookiesFile = cookiesFile,
    ) {
        if (mode == "audio") {
            if (mp3Bitrate > 0) {
                // audioSource permite forzar una fuente concreta (TikTok: el
                // MP4 con AAC) para que FFmpeg convierta de verdad al bitrate
                // elegido; si la fuente ya es MP3, yt-dlp copia sin recodificar.
                addOption("-f", audioSource ?: "ba/b")
                addOption("-x")
                addOption("--audio-format", "mp3")
                addOption("--audio-quality", "${mp3Bitrate}K")
            } else {
                val exact = audioFormatId?.takeIf { it.isNotBlank() && it != "best" }
                addOption("-f", exact ?: audioSource ?: "ba/b")
                addOption("-x")
                addOption("--audio-format", "best")
            }
        } else {
            val exact = formatId?.takeIf { it.isNotBlank() }
            val selector = when {
                // TikTok suele servir formatos ya multiplexados (video+audio):
                // pedir el format_id solo evita intentar fusionar una pista
                // de audio que no existe.
                exact != null && muxedOnly -> exact
                exact != null ->
                    // Preferimos AAC (m4a) para que el MP4 final sea compatible con
                    // la galería y reproductores de Android. Opus obliga a MKV.
                    "$exact+ba[ext=m4a]/$exact+ba/$exact"
                muxedOnly && height > 0 -> "b[height<=$height]/b"
                muxedOnly -> "b"
                height > 0 -> "bv*[height<=$height]+ba[ext=m4a]/bv*[height<=$height]+ba/b[height<=$height]/bv*+ba/b"
                else -> "bv*+ba[ext=m4a]/bv*+ba/b"
            }
            addOption("-f", selector)
            addOption("--merge-output-format", "mp4/mkv")
        }
    }

    private suspend fun executeDownload(
        context: Context,
        url: String,
        workDir: File,
        baseName: String,
        processId: String?,
        onProgress: (Float, String) -> Unit,
        onStatus: (String) -> Unit,
        youtubeClient: String? = null,
        cookiesFile: File? = null,
        configure: YoutubeDLRequest.() -> Unit,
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
                addOption("-o", outputTemplate)
                if (!youtubeClient.isNullOrBlank()) {
                    addOption("--extractor-args", "youtube:player_client=$youtubeClient")
                }
                if (cookiesFile != null && cookiesFile.exists() && cookiesFile.length() > 0L) {
                    addOption("--cookies", cookiesFile.absolutePath)
                }
                configure()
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
                throw PinvaultException("yt-dlp falló: ${describe(e)}")
            }

            val candidates = workDir.listFiles { file ->
                file.isFile &&
                    file.name.startsWith("$safeBase.") &&
                    !file.name.endsWith(".part") &&
                    !file.name.endsWith(".ytdl") &&
                    !file.name.endsWith(".temp")
            }?.sortedWith(
                compareByDescending<File> { !Regex("""\.f\d+\.[^.]+$""").containsMatchIn(it.name) }
                    .thenByDescending { it.length() },
            ).orEmpty()

            val result = candidates.firstOrNull()
                ?: throw PinvaultException("yt-dlp terminó pero no encuentro el archivo descargado.")
            if (result.length() <= 0L) {
                throw PinvaultException("El archivo descargado quedó vacío.")
            }
            result
        }
    }

    /**
     * Actualiza yt-dlp desde GitHub (canal stable). Es la vía para corregir
     * cambios de YouTube sin publicar otra versión de la app.
     */
    suspend fun update(
        context: Context,
        onStatus: (String) -> Unit = {},
    ): String = runMutex.withLock {
        ensureInitialized(context, onStatus)
        withContext(Dispatchers.IO) {
            val app = context.applicationContext
            onStatus("Buscando la última versión de yt-dlp…")
            try {
                YoutubeDL.getInstance().updateYoutubeDL(
                    app,
                    YoutubeDL.UpdateChannel.STABLE,
                )
            } catch (e: Throwable) {
                throw PinvaultException("No pude actualizar yt-dlp: ${describe(e)}")
            }
            val version = version(app) ?: BUNDLED_YTDLP_VERSION
            app.getSharedPreferences(PREFS, 0)
                .edit()
                .putString(PREF_USER, version)
                .apply()
            version
        }
    }

    fun videoExtension(file: File): String {
        return file.extension.lowercase(Locale.ROOT).ifBlank { "mp4" }
    }

    fun cancel(processId: String) {
        runCatching { YoutubeDL.getInstance().destroyProcessById(processId) }
    }
}
