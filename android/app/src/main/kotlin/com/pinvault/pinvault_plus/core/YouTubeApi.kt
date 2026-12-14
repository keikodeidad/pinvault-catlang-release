package com.pinvault.pinvault_plus.core

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.URI
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Resuelve un video de YouTube con yt-dlp y normaliza sus formatos.
 *
 * La lista de calidades es dinámica: no imponemos 360/720/1080. Se muestran
 * todas las resoluciones que YouTube publique (incluidas 1440p y 2160p) y
 * todas las pistas de audio disponibles (M4A/AAC y WebM/Opus).
 */
object YouTubeApi {

    private val videoIdPattern = Regex("""^[A-Za-z0-9_-]{11}$""")
    private val allowedHosts = setOf(
        "youtube.com",
        "www.youtube.com",
        "m.youtube.com",
        "music.youtube.com",
        "youtu.be",
        "youtube-nocookie.com",
        "www.youtube-nocookie.com",
    )

    private const val TAG = "YouTubeApi"

    /**
     * Clientes de YouTube en orden de intento.
     *
     * youtubedl-android no incluye un runtime JS (Deno/QuickJS), así que yt-dlp
     * sólo puede usar el cliente `visionos` sin PO tokens. Los clientes `web`,
     * `android`, `ios`... exigen PO token y devuelven "Sign in to confirm
     * you're not a bot" o "No video formats found". Por eso el orden por
     * defecto es:
     *
     *  - Sin sesión: `null` (yt-dlp elige `visionos`) → `ios_producer` (H.264
     *    hasta 1080p, tampoco exige PO token) → resto como último recurso.
     *  - Con sesión: `web` (funciona con cookies) → `tv_samsung` → ... →
     *    `null` (`visionos`) por si las cookies no eran de una cuenta logueada.
     *
     * `null` significa "sin --extractor-args" (cliente predeterminado).
     */
    fun clientAttempts(hasSession: Boolean): List<String?> =
        if (hasSession) {
            listOf("web", "tv_samsung", "web_embedded", null, "ios_producer")
        } else {
            listOf(null, "ios_producer", "tv_samsung", "web_embedded", "mweb", "android")
        }

    /** Errores de los que merece la pena recuperarse probando otro cliente. */
    fun isRetryable(message: String?): Boolean {
        val lower = message.orEmpty().lowercase()
        if (lower.isBlank()) return true
        return listOf(
            "sign in to confirm",
            "not a bot",
            "no video formats",
            "403",
            "forbidden",
            "drm protected",
            "unable to extract",
            "failed to extract",
            "failed to parse",
            "player response",
            "try again later",
            "temporarily",
            "timed out",
            "timeout",
            "http error 429",
            "429:",
            "nsig",
            "n challenge",
        ).any { it in lower }
    }

    /** Errores definitivos: no tiene sentido seguir probando clientes. */
    fun isFatal(message: String?): Boolean {
        val lower = message.orEmpty().lowercase()
        if (lower.isBlank()) return false
        return listOf(
            "private video",
            "video unavailable",
            "not available in your country",
            "members-only",
            "confirm your age",
            "age-restricted",
            "age restricted",
            "live event will begin",
            "premieres in",
            "unsupported url",
            "incomplete youtube id",
            "playlist",
            "requested format is not available",
        ).any { it in lower }
    }

    suspend fun resolve(
        context: Context,
        input: String,
        onStatus: (String) -> Unit = {},
    ): YouTubeVideoInfo = withContext(Dispatchers.IO) {
        val url = normalize(input)
        val app = context.applicationContext
        val cookies = activeCookies(app, "youtube")
        val attempts = clientAttempts(cookies != null)
        var lastError: String? = null
        var botBlocked = false

        for ((index, client) in attempts.withIndex()) {
            val label = client ?: "predeterminado"
            try {
                onStatus(
                    if (index == 0) "Leyendo YouTube…"
                    else "Reintentando con cliente $label…",
                )
                val json = VideoEngine.metadata(
                    context = app,
                    url = url,
                    onStatus = onStatus,
                    youtubeClient = client,
                    cookiesFile = cookies,
                )
                val info = parse(url, json, client ?: "default")
                Log.i(TAG, "resolved ${info.id} with client $label")
                return@withContext info
            } catch (e: PinvaultException) {
                val message = e.message.orEmpty()
                lastError = message
                if (isBotError(message)) botBlocked = true
                Log.w(TAG, "client $label failed: ${firstLine(message)}")
                if (isFatal(message) || !isRetryable(message)) {
                    throw PinvaultException(friendlyMessage(message))
                }
            } catch (e: Throwable) {
                val message = e.message ?: e.toString()
                lastError = message
                if (isBotError(message)) botBlocked = true
                Log.w(TAG, "client $label error: ${firstLine(message)}")
                if (isFatal(message) || !isRetryable(message)) {
                    throw PinvaultException(friendlyMessage(message))
                }
            }
        }

        val message = if (botBlocked && cookies != null) {
            "YouTube rechazó la sesión guardada. Vuelve a conectar tu cuenta en YouTube."
        } else {
            friendlyMessage(lastError)
        }
        throw PinvaultException(message)
    }

    fun isBotError(message: String?): Boolean {
        val lower = message.orEmpty().lowercase()
        return "sign in to confirm" in lower ||
            "not a bot" in lower ||
            "bot detection" in lower
    }

    private fun firstLine(message: String): String =
        message.lineSequence()
            .map { it.removePrefix("ERROR: ").trim() }
            .firstOrNull { it.isNotBlank() }
            .orEmpty()
            .take(180)

    /**
     * Cookies que yt-dlp debe usar. Sólo las pasamos si la sesión pertenece a
     * una cuenta logueada: YouTube deja cookies incluso sin iniciar sesión y
     * usarlas con `--cookies` cambia el comportamiento del extractor (fuerza
     * clientes autenticados que necesitan PO token) sin aportar ventajas.
     */
    fun activeCookies(context: Context, network: String = "youtube"): File? {
        val info = CookieStore.info(context, network)
        val loggedIn = info["loggedIn"] as? Boolean == true
        return if (loggedIn) CookieStore.existingFile(context, network) else null
    }

    /**
     * YouTube devuelve errores largos en inglés (bot check, vídeo privado,
     * restricción de edad…). Traducimos los casos habituales a algo que el
     * usuario pueda entender y accionar.
     */
    fun friendlyMessage(raw: String?): String {
        val text = raw?.trim().orEmpty()
        if (text.isBlank()) return "No pude leer el video."
        val first = firstLine(text)
        val lower = text.lowercase()
        return when {
            "sign in to confirm" in lower || "not a bot" in lower ->
                "YouTube pidió verificar que no eres un robot desde esta conexión. " +
                    "Conecta tu cuenta en la pantalla de YouTube o cambia de red (Wi-Fi/datos)."
            "no video formats found" in lower ->
                "YouTube no devolvió formatos para este video en esta conexión. " +
                    "Prueba a conectar tu cuenta de YouTube o toca Actualizar yt-dlp en Ajustes."
            "confirm your age" in lower || "age-restricted" in lower || "age restricted" in lower ->
                "Ese video tiene restricción de edad. Conecta una cuenta de YouTube mayor de edad para poder bajarlo."
            "private video" in lower ->
                "Ese video es privado."
            "members-only" in lower ->
                "Ese video es solo para miembros del canal."
            "video unavailable" in lower || "not available in your country" in lower ->
                "Ese video no está disponible en tu región, fue eliminado o es un estreno pendiente."
            "live event will begin" in lower || "premieres in" in lower ->
                "El directo todavía no empieza. Espera a que termine para descargarlo."
            "requested format is not available" in lower ->
                "Esa calidad ya no está disponible. Vuelve a analizar el video y elige otra."
            "http error 403" in lower || "403: forbidden" in lower ->
                "YouTube bloqueó la descarga (403). Prueba otra calidad, conecta tu cuenta o actualiza yt-dlp en Ajustes."
            "http error 429" in lower ->
                "YouTube limitó las descargas por ahora. Espera unos minutos e inténtalo de nuevo."
            "drm protected" in lower ->
                "YouTube marcó este video como protegido (DRM) para este cliente. Prueba con otra calidad o conecta tu cuenta."
            "unsupported url" in lower ->
                "Ese enlace no es un video compatible de YouTube."
            else -> first.take(220).ifBlank { "No pude leer el video." }
        }
    }

    /**
     * Acepta watch, Shorts, live, youtu.be, embed y un id suelto. Devuelve
     * siempre una URL canónica de watch para eliminar listas y parámetros.
     */
    fun normalize(input: String): String {
        val raw = input.trim()
        if (raw.isEmpty()) {
            throw PinvaultException("Pega un enlace de YouTube.")
        }
        if (videoIdPattern.matches(raw)) {
            return "https://www.youtube.com/watch?v=$raw"
        }

        val extracted = Regex("""https?://[^\s<>"']+""", RegexOption.IGNORE_CASE)
            .find(raw)
            ?.value
            ?: raw
        val candidate = if (extracted.startsWith("http", ignoreCase = true)) {
            extracted
        } else {
            "https://$extracted"
        }
        val uri = runCatching { URI(candidate) }.getOrNull()
            ?: throw PinvaultException("No reconozco ese enlace de YouTube.")
        val host = uri.host?.lowercase()?.trimEnd('.')
            ?: throw PinvaultException("No reconozco ese enlace de YouTube.")
        if (host !in allowedHosts) {
            throw PinvaultException("Ese enlace no es de YouTube. Pega un video o un Short.")
        }

        val path = uri.path.orEmpty()
        if (path.startsWith("/playlist")) {
            throw PinvaultException(
                "Esta versión descarga un video a la vez. Abre el video de la lista y pega su enlace.",
            )
        }

        val query = parseQuery(uri.rawQuery)
        val fromQuery = query["v"]
        val fromPath = when {
            host == "youtu.be" -> path.trim('/').split('/').firstOrNull()
            path.startsWith("/shorts/") -> path.removePrefix("/shorts/").substringBefore('/')
            path.startsWith("/live/") -> path.removePrefix("/live/").substringBefore('/')
            path.startsWith("/embed/") -> path.removePrefix("/embed/").substringBefore('/')
            path.startsWith("/v/") -> path.removePrefix("/v/").substringBefore('/')
            else -> null
        }
        val id = (fromQuery ?: fromPath)
            ?.takeIf { videoIdPattern.matches(it) }
            ?: throw PinvaultException(
                "No encontré el video en ese enlace. Usa un enlace de video o de Short.",
            )
        return "https://www.youtube.com/watch?v=$id"
    }

    private fun parseQuery(rawQuery: String?): Map<String, String> {
        if (rawQuery.isNullOrBlank()) return emptyMap()
        return rawQuery
            .split('&')
            .mapNotNull { part ->
                val index = part.indexOf('=')
                if (index <= 0) return@mapNotNull null
                val key = part.substring(0, index)
                val value = part.substring(index + 1)
                key to value
            }
            .toMap()
    }

    private fun parse(url: String, json: String, client: String): YouTubeVideoInfo {
        val root = runCatching { JSONObject(json) }.getOrElse {
            throw PinvaultException("yt-dlp devolvió datos que no pude leer.")
        }
        if (root.optString("_type") == "playlist") {
            throw PinvaultException(
                "Esta versión descarga un video a la vez. Abre un video de la lista y pega su enlace.",
            )
        }

        val title = root.stringOrNull("title") ?: "Video de YouTube"
        val duration = root.intOrNull("duration")
            ?: parseDuration(root.stringOrNull("duration_string"))
        val liveStatus = root.stringOrNull("live_status")
        val isLive = root.optBoolean("is_live", false) ||
            liveStatus == "is_live" ||
            liveStatus == "is_upcoming"
        val id = root.stringOrNull("id") ?: "youtube"

        val formats = root.optJSONArray("formats") ?: JSONArray()
        val videoByHeight = linkedMapOf<Int, VideoCandidate>()
        val audioByKey = linkedMapOf<String, AudioCandidate>()

        for (index in 0 until formats.length()) {
            val format = formats.optJSONObject(index) ?: continue
            val ext = format.optString("ext", "").lowercase()
            val protocol = format.optString("protocol", "").lowercase()
            if (ext == "mhtml" || protocol.contains("mhtml")) continue
            val vcodec = format.optString("vcodec", "none")
            val acodec = format.optString("acodec", "none")
            val formatId = format.stringOrNull("format_id") ?: continue
            val bytes = positiveLong(
                format.optLong("filesize", 0L),
                format.optLong("filesize_approx", 0L),
            )

            if (vcodec != "none" && vcodec.isNotBlank()) {
                val width = format.optInt("width", 0)
                val height = format.optInt("height", 0)
                if (width <= 0 || height <= 0) continue
                // YouTube también publica los mismos tamaños como HLS (m3u8).
                // Esos formatos no traen tamaño y en el teléfono responden 403
                // con frecuencia. Preferimos siempre el DASH por HTTPS.
                val protocol = format.optString("protocol", "").lowercase()
                if (protocol.contains("m3u8")) continue
                // Las historias/thumbnails de YouTube aparecen como formatos
                // mhtml con alturas de 27, 45 o 90 px. La calidad real empieza
                // en 144p.
                val side = min(width, height)
                if (side < 144) continue
                val fps = format.optDouble("fps", 0.0).takeIf { it.isFinite() } ?: 0.0
                val tbr = format.optDouble("tbr", 0.0).takeIf { it.isFinite() } ?: 0.0
                val candidate = VideoCandidate(
                    formatId = formatId,
                    width = width,
                    height = height,
                    side = side,
                    fps = fps,
                    ext = ext,
                    codec = vcodec,
                    dynamicRange = format.stringOrNull("dynamic_range")
                        ?.takeIf { it != "SDR" },
                    bytes = bytes,
                    muxed = acodec != "none" && acodec.isNotBlank(),
                    score = videoScore(ext, vcodec, fps, tbr),
                )
                val previous = videoByHeight[side]
                if (previous == null || candidate.score > previous.score) {
                    videoByHeight[side] = candidate
                }
            } else if (acodec != "none" && acodec.isNotBlank()) {
                if (formatId.contains("-drc")) continue
                val protocol = format.optString("protocol", "").lowercase()
                if (protocol.contains("m3u8")) continue
                var abr = format.optDouble("abr", 0.0)
                if (!abr.isFinite() || abr <= 0.0) {
                    if (bytes > 0 && duration > 0) {
                        abr = bytes * 8.0 / duration / 1000.0
                    }
                }
                if (!abr.isFinite() || abr < 24.0) continue
                val key = "$ext|${audioFamily(acodec)}|${abr.roundToInt()}"
                val candidate = AudioCandidate(
                    formatId = formatId,
                    ext = ext,
                    abr = abr,
                    codec = acodec,
                    bytes = bytes,
                    label = audioLabel(ext, acodec, abr),
                    score = abr * 1000.0 + bytes.coerceAtMost(1_000_000_000L) / 1000.0,
                )
                val previous = audioByKey[key]
                if (previous == null || candidate.score > previous.score) {
                    audioByKey[key] = candidate
                }
            }
        }

        val audio = audioByKey.values
            .sortedWith(compareByDescending<AudioCandidate> { it.abr }.thenBy { it.label })
            .map {
                YouTubeAudioFormat(
                    formatId = it.formatId,
                    ext = it.ext,
                    abr = it.abr,
                    codec = it.codec,
                    bytes = it.bytes,
                    label = it.label,
                )
            }
        val bestAudioBytes = audioByKey.values.maxOfOrNull { it.bytes } ?: 0L
        val video = videoByHeight.values
            .sortedByDescending { it.side }
            .map {
                YouTubeQuality(
                    height = it.side,
                    width = it.width,
                    videoHeight = it.height,
                    fps = it.fps,
                    ext = it.ext,
                    codec = it.codec,
                    dynamicRange = it.dynamicRange,
                    bytes = if (it.muxed) it.bytes else it.bytes + bestAudioBytes,
                    formatId = it.formatId,
                    muxed = it.muxed,
                )
            }

        return YouTubeVideoInfo(
            id = id,
            title = title,
            author = root.stringOrNull("channel") ?: root.stringOrNull("uploader"),
            thumbnail = thumbnail(root),
            duration = duration.coerceAtLeast(0),
            isLive = isLive,
            sourceUrl = url,
            videoQualities = video,
            audioQualities = audio,
            client = client,
        )
    }

    private fun thumbnail(root: JSONObject): String? {
        root.stringOrNull("thumbnail")?.let { return it }
        val thumbnails = root.optJSONArray("thumbnails") ?: return null
        var best: String? = null
        var bestWidth = -1
        for (index in 0 until thumbnails.length()) {
            val item = thumbnails.optJSONObject(index) ?: continue
            val url = item.stringOrNull("url") ?: continue
            val width = item.optInt("width", 0)
            if (width > bestWidth) {
                bestWidth = width
                best = url
            }
        }
        return best
    }

    private fun videoScore(ext: String, vcodec: String, fps: Double, tbr: Double): Double {
        var score = fps * 1000.0 + tbr
        if (ext == "mp4") score += 200_000.0
        if (vcodec.startsWith("avc1") || vcodec.startsWith("h264")) score += 400_000.0
        if (vcodec.startsWith("av01")) score += 100_000.0
        return score
    }

    private fun audioFamily(codec: String): String = when {
        codec.startsWith("mp4a") -> "aac"
        codec.startsWith("opus") -> "opus"
        codec.startsWith("vorbis") -> "vorbis"
        else -> codec.substringBefore('.').lowercase()
    }

    private fun audioLabel(ext: String, codec: String, abr: Double): String {
        val name = when {
            ext == "m4a" || codec.startsWith("mp4a") -> "M4A"
            ext == "webm" && codec.startsWith("opus") -> "Opus"
            ext == "opus" -> "Opus"
            ext == "ogg" -> "OGG"
            ext == "mp4" -> "AAC"
            ext.isBlank() -> "Audio"
            else -> ext.uppercase()
        }
        return "$name · ${abr.roundToInt()} kbps"
    }

    private fun parseDuration(value: String?): Int {
        if (value.isNullOrBlank()) return 0
        val parts = value.split(':')
        return parts.fold(0) { total, part ->
            total * 60 + (part.toIntOrNull() ?: 0)
        }
    }

    private fun positiveLong(vararg values: Long): Long =
        values.firstOrNull { it > 0L } ?: 0L

    private data class VideoCandidate(
        val formatId: String,
        val width: Int,
        val height: Int,
        val side: Int,
        val fps: Double,
        val ext: String,
        val codec: String,
        val dynamicRange: String?,
        val bytes: Long,
        val muxed: Boolean,
        val score: Double,
    )

    private data class AudioCandidate(
        val formatId: String,
        val ext: String,
        val abr: Double,
        val codec: String,
        val bytes: Long,
        val label: String,
        val score: Double,
    )
}
