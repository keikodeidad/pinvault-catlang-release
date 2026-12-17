package com.pinvault.pinvault_plus.core

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Resuelve videos de TikTok con yt-dlp.
 *
 * yt-dlp ya soporta TikTok nativamente. Solo necesitamos normalizar la URL
 * y parsear el JSON que devuelve yt-dlp.
 */
object TikTokApi {

    private val videoIdPattern = Regex("""^\d{15,25}$""")
    private val videoPathPattern = Regex("""/(?:video|v|photo)/(\d{10,25})""")
    private val allowedHosts = setOf(
        "tiktok.com",
        "www.tiktok.com",
        "m.tiktok.com",
        "vm.tiktok.com",
        "vt.tiktok.com",
        "tiktokv.com",
        "www.tiktokv.com",
    )

    const val TAG = "TikTokApi"

    suspend fun resolve(
        context: Context,
        input: String,
        onStatus: (String) -> Unit = {},
    ): YouTubeVideoInfo = withContext(Dispatchers.IO) {
        val url = normalize(input)
        onStatus("Leyendo TikTok…")
        try {
            val json = VideoEngine.metadata(
                context.applicationContext,
                url,
                onStatus,
                cookiesFile = CookieStore.existingFile(context, "tiktok"),
            )
            parse(url, json)
        } catch (e: PinvaultException) {
            throw PinvaultException(friendlyMessage(e.message))
        } catch (e: Throwable) {
            throw PinvaultException(friendlyMessage(e.message))
        }
    }

    /**
     * Normaliza enlaces de TikTok a formato canónico.
     * Acepta: video normal, vm.tiktok.com, vt.tiktok.com, www.tiktok.com/t/..., ID numérico.
     */
    fun normalize(input: String): String {
        val raw = input.trim()
        if (raw.isEmpty()) {
            throw PinvaultException("Pega un enlace de TikTok.")
        }

        // ID numérico directo
        if (videoIdPattern.matches(raw)) {
            return "https://www.tiktok.com/@user/video/$raw"
        }

        val extracted = Regex("""https?://[^\s<>"']+""", RegexOption.IGNORE_CASE)
            .find(raw)
            ?.value
            ?.trimEnd('.', ',', ';', ')', ']')
            ?: raw
        val candidate = if (extracted.startsWith("http", ignoreCase = true)) {
            extracted
        } else {
            "https://${extracted.trimStart('/')}"
        }

        val uri = try {
            java.net.URI(candidate)
        } catch (_: Throwable) {
            throw PinvaultException("No reconozco ese enlace de TikTok.")
        }
        val host = uri.host?.lowercase()?.trimEnd('.')
            ?: throw PinvaultException("No reconozco ese enlace de TikTok.")
        if (host !in allowedHosts) {
            throw PinvaultException("Ese enlace no es de TikTok.")
        }

        // Enlaces cortos: yt-dlp sigue la redirección por su cuenta.
        if (host == "vm.tiktok.com" || host == "vt.tiktok.com" ||
            host == "tiktokv.com" || host == "www.tiktokv.com"
        ) {
            return candidate
        }

        val path = uri.path.orEmpty()
        val videoId = videoPathPattern.find(path)?.groupValues?.getOrNull(1)
        if (videoId != null) {
            return "https://www.tiktok.com/@user/video/$videoId"
        }

        // www.tiktok.com/t/ZT... también es un enlace corto de compartir.
        if (path.startsWith("/t/")) {
            return candidate
        }

        throw PinvaultException(
            "No encontré el video en ese enlace. Usa un enlace de video de TikTok."
        )
    }

    private fun parse(url: String, json: String): YouTubeVideoInfo {
        val root = try {
            JSONObject(json)
        } catch (e: Exception) {
            throw PinvaultException("TikTok devolvió datos que no pude leer.")
        }
        
        // TikTok a veces devuelve playlist si es perfil, pero normalizamos a video único
        if (root.optString("_type") == "playlist" || root.optString("_type") == "multi_video") {
            throw PinvaultException(
                "Esta versión descarga un video a la vez. Abre el video individual y pega su enlace."
            )
        }

        val title = root.stringOrNull("title") ?: root.stringOrNull("description") ?: "Video de TikTok"
        val duration = root.intOrNull("duration") ?: 0
        val isLive = root.optBoolean("is_live", false)
        val id = root.stringOrNull("id") ?: "tiktok"
        val author = root.stringOrNull("uploader") ?: root.stringOrNull("channel") ?: root.stringOrNull("creator")
        val thumbnail = thumbnail(root)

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
                // Evitar HLS/m3u8 en TikTok (suelen dar 403)
                if (protocol.contains("m3u8")) continue
                val fps = format.optDouble("fps", 0.0).takeIf { it.isFinite() } ?: 0.0
                val tbr = format.optDouble("tbr", 0.0).takeIf { it.isFinite() } ?: 0.0
                val candidate = VideoCandidate(
                    formatId = formatId,
                    width = width,
                    height = height,
                    side = min(width, height),
                    fps = fps,
                    ext = ext,
                    codec = vcodec,
                    dynamicRange = format.stringOrNull("dynamic_range")?.takeIf { it != "SDR" },
                    bytes = bytes,
                    muxed = acodec != "none" && acodec.isNotBlank(),
                    score = videoScore(ext, vcodec, fps, tbr),
                )
                val previous = videoByHeight[min(width, height)]
                if (previous == null || candidate.score > previous.score) {
                    videoByHeight[min(width, height)] = candidate
                }
            } else if (acodec != "none" && acodec.isNotBlank()) {
                if (formatId.contains("-drc")) continue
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
            author = author,
            thumbnail = thumbnail,
            duration = duration.coerceAtLeast(0),
            isLive = isLive,
            sourceUrl = url,
            videoQualities = video,
            audioQualities = audio,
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

    fun friendlyMessage(raw: String?): String {
        val text = raw?.trim().orEmpty()
        if (text.isBlank()) return "No pude leer el video."
        val first = text
            .lineSequence()
            .map { it.removePrefix("ERROR: ").trim() }
            .firstOrNull { it.isNotBlank() }
            .orEmpty()
        val lower = first.lowercase()
        return when {
            "geo" in lower || "region" in lower || "country" in lower ->
                "Este video no está disponible en tu región."
            "private" in lower || "friends only" in lower ->
                "Este video es privado o solo para amigos."
            "removed" in lower || "deleted" in lower ->
                "Este video fue eliminado."
            "unavailable" in lower ->
                "Este video no está disponible."
            "login" in lower || "sign in" in lower ->
                "TikTok pide iniciar sesión. Intenta abrir el enlace en el navegador primero."
            "unsupported url" in lower ->
                "Ese enlace no es un video compatible de TikTok."
            "http error 403" in lower || "403: forbidden" in lower ->
                "TikTok bloqueó la descarga (403). Intenta de nuevo en unos minutos."
            "http error 429" in lower ->
                "TikTok limitó las descargas por ahora. Espera unos minutos."
            else -> first.take(220).ifBlank { "No pude leer el video." }
        }
    }
}