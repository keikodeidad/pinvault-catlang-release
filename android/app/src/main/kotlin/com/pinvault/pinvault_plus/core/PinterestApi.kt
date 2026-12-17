package com.pinvault.pinvault_plus.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import kotlin.random.Random

/**
 * Cliente de la API web pública de Pinterest.
 *
 * No usamos la API oficial v5 porque exige OAuth y no permite leer tableros
 * de terceros. Usamos los mismos recursos que la web pública, con los headers
 * que Pinterest espera. No hay login: solo contenido público.
 */
class PinterestApi(
    private val client: OkHttpClient = defaultClient(),
) {
    companion object {
        const val USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        private const val BASE = "https://www.pinterest.com"

        fun defaultClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .writeTimeout(60, TimeUnit.SECONDS)
            .followRedirects(true)
            .build()
    }

    @Volatile
    private var appVersion = "a89153f"

    @Volatile
    private var csrfToken = randomToken()

    /**
     * Pines crudos ya descargados (p. ej. del feed de relacionados). Pinterest
     * usa IDs codificados para algunos pines ("e1_...") que no se pueden pedir
     * de nuevo con `PinResource`; guardarlos permite descargarlos y abrirlos sin
     * volver a resolverlos.
     */
    private val pinCache = ConcurrentHashMap<String, JSONObject>()

    fun cachePin(pin: JSONObject) {
        val id = pin.stringOrNull("id") ?: pin.stringOrNull("entityId") ?: return
        pinCache[id] = pin
        pin.stringOrNull("entityId")?.let { pinCache[it] = pin }
    }

    fun cachedPin(id: String): JSONObject? = pinCache[id]

    fun pinTarget(
        media: PinMedia,
        sourceUrl: String? = null,
        fallbackId: String? = null,
    ): ResolvedTarget {
        val id = media.id.ifBlank { fallbackId.orEmpty() }
        val subtitle = listOfNotNull(media.author, media.boardName)
            .joinToString(" · ")
            .ifBlank { "Pinterest" }
        return ResolvedTarget(
            network = "pinterest",
            kind = TargetKind.PIN,
            title = media.title.ifBlank { "Pin $id" },
            subtitle = subtitle,
            cover = media.thumbnail,
            total = media.files.size.coerceAtLeast(1),
            items = if (media.files.isEmpty()) emptyList() else listOf(media),
            sourceUrl = sourceUrl
                ?: media.sourceUrl
                ?: "https://www.pinterest.com/pin/$id/",
            pinId = id,
            owner = media.author,
            boardName = media.boardName,
        )
    }

    private fun randomToken(): String {
        val chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        return (1..32).map { chars[Random.nextInt(chars.length)] }.joinToString("")
    }

    suspend fun resolve(
        input: String,
        previewLimit: Int = 30,
        imageQuality: String = "orig",
    ): ResolvedTarget = withContext(Dispatchers.IO) {
        var target = PinterestUrl.parse(input)
            ?: throw PinvaultException("No reconozco ese enlace. Pega un pin o un tablero de Pinterest.")

        if (target is PinterestTarget.Short) {
            val resolved = resolveShort(target.code)
            target = PinterestUrl.parse(resolved)
                ?: throw PinvaultException("El enlace corto no apunta a un pin o tablero válido.")
        }

        when (target) {
            is PinterestTarget.Pin -> resolvePin(target, imageQuality)
            is PinterestTarget.Board -> resolveBoard(target, previewLimit, imageQuality)
            is PinterestTarget.Section -> resolveSection(target, previewLimit, imageQuality)
            is PinterestTarget.Short -> throw PinvaultException("No se pudo resolver el enlace corto.")
        }
    }

    private suspend fun resolvePin(
        target: PinterestTarget.Pin,
        imageQuality: String,
    ): ResolvedTarget {
        val pin = runCatching { pin(target.id) }.getOrNull()
            ?: cachedPin(target.id)
            ?: throw PinvaultException("No pude abrir ese pin de Pinterest.")
        val media = toPinMedia(pin, imageQuality)
        val title = media.title.ifBlank { "Pin ${target.id}" }
        val subtitle = listOfNotNull(media.author, media.boardName)
            .joinToString(" · ")
            .ifBlank { "Pinterest" }
        return ResolvedTarget(
            network = "pinterest",
            kind = TargetKind.PIN,
            title = title,
            subtitle = subtitle,
            cover = media.thumbnail,
            total = media.files.size.coerceAtLeast(1),
            items = if (media.files.isEmpty()) emptyList() else listOf(media),
            sourceUrl = target.url,
            pinId = target.id,
        )
    }

    private suspend fun resolveBoard(
        target: PinterestTarget.Board,
        previewLimit: Int,
        imageQuality: String,
    ): ResolvedTarget {
        val board = board(target.user, target.slug)
        val boardId = board.stringOrNull("id")
        val name = board.stringOrNull("name") ?: target.slug
        val owner = board.optJSONObject("owner")?.stringOrNull("username") ?: target.user
        val pinCount = board.optInt("pin_count", 0)

        val pins = if (boardId != null) {
            runCatching { boardPins(boardId, previewLimit) }.getOrElse {
                boardPinsFromHtml(target.url, boardId).take(previewLimit)
            }
        } else {
            boardPinsFromHtml(target.url, null).take(previewLimit)
        }

        val items = pins.mapNotNull { pin ->
            runCatching { toPinMedia(pin, imageQuality) }.getOrNull()
                ?.takeIf { it.files.isNotEmpty() }
        }
        val cover = board.stringOrNull("image_cover_hd_url")
            ?: board.optJSONObject("cover_images")?.let { covers ->
                covers.keys().asSequence().mapNotNull { covers.optJSONObject(it)?.stringOrNull("url") }.firstOrNull()
            }
            ?: items.firstOrNull()?.thumbnail

        return ResolvedTarget(
            network = "pinterest",
            kind = TargetKind.BOARD,
            title = name,
            subtitle = "@$owner" + if (pinCount > 0) " · $pinCount pines" else "",
            cover = cover,
            total = if (pinCount > 0) pinCount else items.size,
            items = items,
            sourceUrl = target.url,
            boardId = boardId,
            owner = owner,
            boardName = name,
        )
    }

    private suspend fun resolveSection(
        target: PinterestTarget.Section,
        previewLimit: Int,
        imageQuality: String,
    ): ResolvedTarget {
        val section = boardSection(target.user, target.slug, target.section)
        val sectionId = section.stringOrNull("id")
            ?: throw PinvaultException("No se pudo leer esa sección del tablero.")
        val title = section.stringOrNull("title") ?: target.section
        val board = section.optJSONObject("board")
        val boardName = board?.stringOrNull("name") ?: target.slug
        val owner = board?.optJSONObject("owner")?.stringOrNull("username") ?: target.user
        val pins = sectionPins(sectionId, previewLimit)
        val items = pins.mapNotNull { pin ->
            runCatching { toPinMedia(pin, imageQuality) }.getOrNull()
                ?.takeIf { it.files.isNotEmpty() }
        }
        return ResolvedTarget(
            network = "pinterest",
            kind = TargetKind.SECTION,
            title = title,
            subtitle = "@$owner · $boardName",
            cover = items.firstOrNull()?.thumbnail,
            total = section.optInt("pin_count", 0).takeIf { it > 0 } ?: items.size,
            items = items,
            sourceUrl = target.url,
            boardId = board?.stringOrNull("id"),
            owner = owner,
            boardName = title,
        )
    }

    suspend fun pin(id: String): JSONObject {
        val options = JSONObject()
            .put("id", id)
            .put("field_set_key", "detailed")
        runCatching { call("Pin", options) }.getOrElse { error ->
            val html = fetchHtml("$BASE/pin/$id/")
            PinterestHtml.findPin(html, id)?.let { return it }
            throw error
        }.let { response ->
            val data = dataOf(response)
            if (data is JSONObject) return data
        }
        val html = fetchHtml("$BASE/pin/$id/")
        return PinterestHtml.findPin(html, id)
            ?: throw PinvaultException("Pinterest no devolvió datos de ese pin. Puede ser privado o haber sido eliminado.")
    }

    suspend fun board(user: String, slug: String): JSONObject {
        val options = JSONObject()
            .put("slug", slug)
            .put("username", user)
            .put("field_set_key", "detailed")
        runCatching { call("Board", options) }.getOrElse { error ->
            val html = fetchHtml("$BASE/$user/$slug/")
            PinterestHtml.findBoard(html, slug, user)?.let { return it }
            throw error
        }.let { response ->
            val data = dataOf(response)
            if (data is JSONObject) return data
        }
        val html = fetchHtml("$BASE/$user/$slug/")
        return PinterestHtml.findBoard(html, slug, user)
            ?: throw PinvaultException("No pude abrir ese tablero. Revisa que sea público.")
    }

    suspend fun boardSection(user: String, boardSlug: String, sectionSlug: String): JSONObject {
        val options = JSONObject()
            .put("board_slug", boardSlug)
            .put("section_slug", sectionSlug)
            .put("username", user)
        val response = call("BoardSection", options)
        return dataOf(response) as? JSONObject
            ?: throw PinvaultException("No pude leer esa sección del tablero.")
    }

    suspend fun boardPins(boardId: String, maxItems: Int): List<JSONObject> {
        val result = mutableListOf<JSONObject>()
        val seen = mutableSetOf<String>()
        var bookmarks: JSONArray? = null
        var page = 0

        while (result.size < maxItems && page < 40) {
            val options = JSONObject()
                .put("board_id", boardId)
                .put("field_set_key", "react_grid_pin")
                .put("prepend", false)
                .put("page_size", 50)
            if (bookmarks != null) options.put("bookmarks", bookmarks)

            val response = call("BoardFeed", options)
            val data = dataOf(response)
            val pins = when (data) {
                is JSONArray -> data.objects()
                is JSONObject -> data.optJSONArray("results")?.objects() ?: emptyList()
                else -> emptyList()
            }
            for (pin in pins) {
                if (result.size >= maxItems) break
                val id = pin.stringOrNull("id") ?: pin.stringOrNull("entityId") ?: continue
                if (!seen.add(id)) continue
                if (pin.optJSONObject("images") == null &&
                    pin.optJSONObject("videos") == null &&
                    pin.optJSONObject("story_pin_data") == null &&
                    pin.optJSONObject("carousel_data") == null
                ) {
                    val detailed = runCatching { pin(id) }.getOrNull() ?: continue
                    result.add(detailed)
                } else {
                    result.add(pin)
                }
            }

            val next = bookmarksOf(response)
            if (next == null || next.length() == 0 || isEndBookmark(next.optString(0))) break
            bookmarks = next
            page++
            delay(350 + Random.nextLong(0, 250))
        }
        return result
    }

    suspend fun sectionPins(sectionId: String, maxItems: Int): List<JSONObject> {
        val result = mutableListOf<JSONObject>()
        val seen = mutableSetOf<String>()
        var bookmarks: JSONArray? = null
        var page = 0
        while (result.size < maxItems && page < 40) {
            val options = JSONObject()
                .put("section_id", sectionId)
                .put("page_size", 50)
            if (bookmarks != null) options.put("bookmarks", bookmarks)
            val response = call("BoardSectionPins", options)
            val pins = when (val data = dataOf(response)) {
                is JSONArray -> data.objects()
                is JSONObject -> data.optJSONArray("results")?.objects() ?: emptyList()
                else -> emptyList()
            }
            for (pin in pins) {
                if (result.size >= maxItems) break
                val id = pin.stringOrNull("id") ?: continue
                if (seen.add(id)) result.add(pin)
            }
            val next = bookmarksOf(response) ?: break
            if (next.length() == 0 || isEndBookmark(next.optString(0))) break
            bookmarks = next
            page++
            delay(350)
        }
        return result
    }

    suspend fun relatedPins(pinId: String, maxItems: Int = 40): List<JSONObject> {
        val options = JSONObject()
            .put("pin", pinId)
            .put("add_vase", true)
            .put("pins_only", true)
        val response = call("RelatedPinFeed", options)
        val data = dataOf(response)
        val pins = when (data) {
            is JSONArray -> data.objects()
            is JSONObject -> data.optJSONArray("results")?.objects() ?: emptyList()
            else -> emptyList()
        }
        // Guardamos los pines tal cual: algunos usan IDs codificados que no se
        // pueden recuperar después con PinResource.
        pins.forEach { cachePin(it) }
        return pins.take(maxItems)
    }

    suspend fun resolveShort(code: String): String = withContext(Dispatchers.IO) {
        val attempts = listOf(
            "https://api.pinterest.com/url_shortener/$code/redirect/",
            "https://pin.it/$code",
        )
        for (url in attempts) {
            try {
                val request = Request.Builder()
                    .url(url)
                    .header("User-Agent", USER_AGENT)
                    .header("Accept", "text/html,application/xhtml+xml,*/*;q=0.8")
                    .build()
                client.newCall(request).execute().use { response ->
                    val finalUrl = response.request.url.toString()
                    if (finalUrl.contains("pinterest.") && !finalUrl.contains("pin.it")) {
                        return@withContext finalUrl
                    }
                }
            } catch (_: IOException) {
                // Probamos el siguiente método.
            }
        }
        throw PinvaultException("No pude abrir ese enlace corto de Pinterest.")
    }

    private suspend fun call(resource: String, options: JSONObject): JSONObject =
        withContext(Dispatchers.IO) {
            var lastError: Exception? = null
            repeat(2) { attempt ->
                try {
                    val data = JSONObject().put("options", options).toString()
                    val url = "$BASE/resource/${resource}Resource/get/".toHttpUrl().newBuilder()
                        .addQueryParameter("data", data)
                        .addQueryParameter("source_url", "")
                        .build()
                    val request = Request.Builder()
                        .url(url)
                        .header("User-Agent", USER_AGENT)
                        .header("Accept", "application/json, text/javascript, */*, q=0.01")
                        .header("Accept-Language", "en-US,en;q=0.9")
                        .header("X-Requested-With", "XMLHttpRequest")
                        .header("X-APP-VERSION", appVersion)
                        .header("X-Pinterest-AppState", "active")
                        .header("X-Pinterest-Source-Url", "")
                        .header("X-Pinterest-PWS-Handler", "www/[username].js")
                        .header("Alt-Used", "www.pinterest.com")
                        .header("Cookie", "csrftoken=$csrfToken")
                        .header("Referer", "$BASE/")
                        .build()

                    client.newCall(request).execute().use { response ->
                        val body = response.body?.string().orEmpty()
                        if (response.isSuccessful) {
                            return@withContext JSONObject(body)
                        }
                        if (attempt == 0 && (response.code == 403 || response.code == 429)) {
                            refreshSession()
                            delay(500)
                            lastError = PinvaultException(
                                "Pinterest rechazó la petición (${response.code}). " +
                                    "Se reintentó automáticamente.",
                            )
                            return@repeat
                        }
                        val snippet = body.take(180).replace("\n", " ")
                        throw PinvaultException(
                            when (response.code) {
                                403 -> "Pinterest bloqueó la petición. Abre Pinterest en el navegador una vez y vuelve a intentar."
                                404 -> "Ese pin o tablero ya no existe."
                                429 -> "Pinterest pidió esperar un momento. Intenta de nuevo en unos minutos."
                                else -> "Pinterest respondió ${response.code}: $snippet"
                            },
                        )
                    }
                } catch (e: PinvaultException) {
                    throw e
                } catch (e: Exception) {
                    lastError = e
                    if (attempt == 0) delay(600)
                }
            }
            throw PinvaultException(
                "No pude conectar con Pinterest: ${lastError?.message ?: "error desconocido"}",
            )
        }

    private suspend fun refreshSession() {
        csrfToken = randomToken()
        runCatching {
            val html = fetchHtml("$BASE/")
            val m = Regex(""""appVersion":"([^"]+)"""").find(html)
            m?.groupValues?.getOrNull(1)?.takeIf { it.isNotBlank() }?.let { appVersion = it }
        }
    }

    suspend fun fetchHtml(url: String): String = withContext(Dispatchers.IO) {
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", USER_AGENT)
            .header("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
            .header("Accept-Language", "en-US,en;q=0.9")
            .build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) {
                throw PinvaultException("No pude cargar la página (${response.code}).")
            }
            response.body?.string() ?: throw PinvaultException("Pinterest devolvió una página vacía.")
        }
    }

    private suspend fun boardPinsFromHtml(url: String, boardId: String?): List<JSONObject> {
        val html = runCatching { fetchHtml(url) }.getOrNull() ?: return emptyList()
        val fromState = PinterestHtml.pinsFromState(html, boardId)
        if (fromState.isNotEmpty()) return fromState
        return PinterestHtml.findAllPins(html)
    }

    private fun dataOf(response: JSONObject): Any? {
        val resourceResponse = response.optJSONObject("resource_response")
            ?: throw PinvaultException("Pinterest devolvió una respuesta inesperada.")
        val status = resourceResponse.optString("status")
        if (status.isNotBlank() && status != "success") {
            val message = resourceResponse.optString("message").ifBlank { status }
            throw PinvaultException(message)
        }
        return resourceResponse.opt("data")
    }

    private fun bookmarksOf(response: JSONObject): JSONArray? {
        val resource = response.optJSONObject("resource") ?: return null
        val options = resource.optJSONObject("options") ?: return null
        return options.optJSONArray("bookmarks")
    }

    private fun isEndBookmark(value: String?): Boolean {
        if (value.isNullOrBlank()) return true
        return value == "-end-" || value.startsWith("Y2JOb25lO") || value == "null"
    }

    private fun JSONArray.objects(): List<JSONObject> {
        val list = ArrayList<JSONObject>(length())
        for (i in 0 until length()) optJSONObject(i)?.let { list.add(it) }
        return list
    }

    // ---------------------------------------------------------------------
    // Extracción de medios
    // ---------------------------------------------------------------------

    private fun fallbackPinTitle(id: String): String =
        if (id.startsWith("e1_")) "Pin relacionado" else "Pin $id"

    fun toPinMedia(pin: JSONObject, imageQuality: String = "orig"): PinMedia {
        val id = pin.stringOrNull("id") ?: pin.stringOrNull("entityId") ?: "sin_id"
        val title = sequenceOf(
            pin.stringOrNull("title"),
            pin.stringOrNull("grid_title"),
            pin.stringOrNull("closeup_unified_description"),
            pin.stringOrNull("description"),
            pin.stringOrNull("alt_text"),
        ).filterNotNull().map { it.trim() }.firstOrNull { it.isNotBlank() }
            ?: fallbackPinTitle(id)

        val author = pin.optJSONObject("pinner")?.let {
            it.stringOrNull("full_name") ?: it.stringOrNull("username")
        } ?: pin.optJSONObject("origin_pinner")?.stringOrNull("full_name")

        val boardName = pin.optJSONObject("board")?.stringOrNull("name")
            ?: pin.optJSONObject("pinned_to_board")?.stringOrNull("name")

        val files = mutableListOf<MediaFile>()
        val seen = mutableSetOf<String>()

        fun add(file: MediaFile?) {
            if (file == null || file.url.isBlank()) return
            if (seen.add(file.url)) files.add(file)
        }

        val story = pin.optJSONObject("story_pin_data")
        if (story != null) {
            val pages = story.optJSONArray("pages")
            if (pages != null) {
                for (p in 0 until pages.length()) {
                    val page = pages.optJSONObject(p) ?: continue
                    val blocks = page.optJSONArray("blocks") ?: continue
                    for (b in 0 until blocks.length()) {
                        val block = blocks.optJSONObject(b) ?: continue
                        val type = block.optString("type").lowercase(Locale.ROOT)
                        if (block.optJSONObject("video") != null || type.contains("video")) {
                            block.optJSONObject("video")?.let { add(extractVideo(it)) }
                        } else if (type.contains("image") || block.optJSONObject("image") != null) {
                            add(extractStoryImage(page, block, imageQuality))
                        }
                    }
                }
            }
        }

        val carousel = pin.optJSONObject("carousel_data")
        if (carousel != null) {
            val slots = carousel.optJSONArray("carousel_slots")
            if (slots != null) {
                for (i in 0 until slots.length()) {
                    val slot = slots.optJSONObject(i) ?: continue
                    add(extractCarouselImage(slot, imageQuality))
                }
            }
        }

        if (files.isEmpty()) {
            val videos = pin.optJSONObject("videos")
            if (videos != null) {
                val video = extractVideo(videos)
                add(video)
            }
            if (files.isEmpty() || pin.optBoolean("is_video") || pin.optString("type") == "video") {
                // Los pins de video también tienen imagen de portada; no la usamos
                // como archivo si ya hay video.
            }
            if (files.isEmpty()) add(extractImage(pin.optJSONObject("images"), imageQuality))
        }

        // Fallback: og:image del HTML ya resuelto en otra capa, o thumbnail.
        val thumbnail = bestImageUrl(pin.optJSONObject("images"), "474x")
            ?: files.firstOrNull { it.type == MediaType.IMAGE }?.url
            ?: files.firstOrNull { it.type == MediaType.VIDEO }?.url

        return PinMedia(
            id = id,
            title = title,
            description = pin.stringOrNull("description")?.trim(),
            author = author,
            boardName = boardName,
            files = files,
            thumbnail = thumbnail,
            isVideo = files.any { it.type == MediaType.VIDEO } || pin.optBoolean("is_video"),
            sourceUrl = pin.stringOrNull("seo_url")?.let { "$BASE$it" }
                ?: "https://www.pinterest.com/pin/$id/",
        )
    }

    private fun extractVideo(video: JSONObject): MediaFile? {
        val list = video.optJSONObject("video_list")
        if (list == null) {
            val direct = video.stringOrNull("url") ?: return null
            return MediaFile(
                url = direct.replace("http://", "https://"),
                type = MediaType.VIDEO,
                extension = if (direct.contains(".m3u8")) "mp4" else extensionOf(direct, "mp4"),
                hls = direct.contains(".m3u8"),
            )
        }

        val entries = list.keys().asSequence().mapNotNull { key ->
            list.optJSONObject(key)?.let { key to it }
        }.toList()
        if (entries.isEmpty()) return null

        fun isMp4(entry: Pair<String, JSONObject>): Boolean {
            val url = entry.second.stringOrNull("url") ?: return false
            return url.contains(".mp4") || entry.first.startsWith("V_720P") ||
                entry.first.startsWith("V_540P") || entry.first.startsWith("V_480P")
        }

        val direct = entries.filter { isMp4(it) && !it.second.optString("url").contains(".m3u8") }
            .maxByOrNull { it.second.optInt("width", 0) * it.second.optInt("height", 0) }
        val hlsEntry = entries.firstOrNull { it.first == "V_HLSV4" }
            ?: entries.firstOrNull { it.first == "V_HLSV3_WEB" }
            ?: entries.firstOrNull { it.second.optString("url").contains(".m3u8") }
        val chosen = direct ?: hlsEntry
            ?: entries.maxByOrNull { it.second.optInt("width", 0) * it.second.optInt("height", 0) }
            ?: return null
        val url = chosen.second.stringOrNull("url") ?: return null
        val isHls = url.contains(".m3u8")
        return MediaFile(
            url = url.replace("http://", "https://"),
            type = MediaType.VIDEO,
            extension = if (isHls) "mp4" else extensionOf(url, "mp4"),
            hls = isHls,
            width = chosen.second.optInt("width", 0),
            height = chosen.second.optInt("height", 0),
        )
    }

    private fun extractStoryImage(page: JSONObject, block: JSONObject, quality: String): MediaFile? {
        val image = block.optJSONObject("image")
        val images = image?.optJSONObject("images")
        val fromImages = bestImageUrl(images, if (quality == "orig") "originals" else quality)
            ?: bestImageUrl(images, "orig")
        if (fromImages != null) return mediaFromImageUrl(fromImages)

        val signature = block.stringOrNull("image_signature")
            ?: page.stringOrNull("image_signature")
            ?: return null
        return mediaFromSignature(signature)
    }

    private fun extractCarouselImage(slot: JSONObject, quality: String): MediaFile? {
        val images = slot.optJSONObject("images")
        if (images != null) {
            val best = bestImageUrl(images, if (quality == "orig") "originals" else quality)
                ?: bestImageUrl(images, "orig")
                ?: images.keys().asSequence().mapNotNull { images.optJSONObject(it)?.stringOrNull("url") }
                    .maxByOrNull { it.length }
            if (best != null) {
                val upgraded = best.replace(Regex("""/(\d+x|originals)/"""), "/originals/")
                return mediaFromImageUrl(upgraded)
            }
        }
        val signature = slot.stringOrNull("image_signature") ?: slot.stringOrNull("id") ?: return null
        return mediaFromSignature(signature)
    }

    private fun extractImage(images: JSONObject?, quality: String): MediaFile? {
        if (images == null) return null
        val preferred = when (quality) {
            "736" -> listOf("736x", "564x", "474x", "orig", "originals")
            "474" -> listOf("474x", "564x", "736x", "orig", "originals")
            else -> listOf("orig", "originals", "736x", "564x", "474x")
        }
        for (key in preferred) {
            images.optJSONObject(key)?.stringOrNull("url")?.let { return mediaFromImageUrl(it) }
        }
        val best = images.keys().asSequence()
            .mapNotNull { key -> images.optJSONObject(key)?.let { key to it } }
            .maxByOrNull { (_, value) -> value.optInt("width", 0) * value.optInt("height", 0) }
            ?: return null
        return best.second.stringOrNull("url")?.let { mediaFromImageUrl(it) }
    }

    private fun bestImageUrl(images: JSONObject?, preferred: String): String? {
        if (images == null) return null
        images.optJSONObject(preferred)?.stringOrNull("url")?.let { return it }
        return images.keys().asSequence()
            .mapNotNull { key -> images.optJSONObject(key)?.let { it.optInt("width", 0) to it } }
            .maxByOrNull { it.first }
            ?.second?.stringOrNull("url")
    }

    private fun mediaFromSignature(signature: String): MediaFile? {
        if (signature.length < 6) return null
        val base = "https://i.pinimg.com/originals/${signature.take(2)}/${signature.substring(2, 4)}/${signature.substring(4, 6)}/$signature"
        return mediaFromImageUrl("$base.jpg")
    }

    private fun mediaFromImageUrl(url: String): MediaFile {
        val clean = url.replace("http://", "https://")
        return MediaFile(
            url = clean,
            type = MediaType.IMAGE,
            extension = extensionOf(clean, "jpg"),
        )
    }

    private fun extensionOf(url: String, fallback: String): String {
        val path = url.substringBefore('?').substringBefore('#')
        val ext = path.substringAfterLast('.', "").lowercase(Locale.ROOT)
        return if (ext.length in 2..5 && ext.all { it.isLetterOrDigit() }) ext else fallback
    }
}
