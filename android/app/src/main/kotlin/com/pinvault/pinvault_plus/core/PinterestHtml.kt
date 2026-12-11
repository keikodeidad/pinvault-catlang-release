package com.pinvault.pinvault_plus.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Pinterest cambió varias veces el lugar donde incrusta el estado inicial.
 * Soportamos los tres formatos conocidos:
 *  - <script id="__PWS_INITIAL_PROPS__"> (2025-2026)
 *  - <script id="__PWS_DATA__"> (formato anterior)
 *  - window.__PWS_RELAY_REGISTER_COMPLETED_REQUEST__("...", {...})
 */
object PinterestHtml {

    private val initialPropsRegex = Regex(
        """<script[^>]*id="__PWS_INITIAL_PROPS__"[^>]*>(.*?)</script>""",
        setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE),
    )
    private val pwsDataRegex = Regex(
        """<script[^>]*id="__PWS_DATA__"[^>]*>(.*?)</script>""",
        setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE),
    )
    private val relayMarker = "__PWS_RELAY_REGISTER_COMPLETED_REQUEST__"

    fun initialState(html: String): JSONObject? {
        parseScript(initialPropsRegex, html)?.optJSONObject("initialReduxState")?.let { return it }
        parseScript(pwsDataRegex, html)?.let { data ->
            data.optJSONObject("props")?.optJSONObject("initialReduxState")?.let { return it }
            data.optJSONObject("initialReduxState")?.let { return it }
        }
        val relay = relayPayloads(html)
        for (payload in relay) {
            payload.optJSONObject("data")?.let { return it }
        }
        return null
    }

    fun relayPayloads(html: String): List<JSONObject> {
        val result = mutableListOf<JSONObject>()
        var from = 0
        while (true) {
            val marker = html.indexOf(relayMarker, from)
            if (marker < 0) break
            var p = marker + relayMarker.length
            while (p < html.length && html[p].isWhitespace()) p++
            if (p >= html.length || html[p] != '(') {
                from = p
                continue
            }
            p++
            while (p < html.length && html[p].isWhitespace()) p++
            if (p >= html.length || html[p] != '"') {
                from = p
                continue
            }
            val quoteEnd = html.indexOf("\",", p + 1)
            if (quoteEnd < 0) {
                from = p + 1
                continue
            }
            var jsonStart = quoteEnd + 2
            while (jsonStart < html.length && html[jsonStart].isWhitespace()) jsonStart++
            val json = extractJsonObject(html, jsonStart)
            if (json != null) {
                runCatching { JSONObject(json) }.getOrNull()?.let { result.add(it) }
                from = jsonStart + json.length
            } else {
                from = quoteEnd + 2
            }
        }
        return result
    }

    fun findPin(html: String, pinId: String?): JSONObject? {
        initialState(html)?.let { state ->
            state.optJSONObject("pins")?.let { pins ->
                if (pinId != null && pins.has(pinId)) return pins.getJSONObject(pinId)
                if (pinId != null) {
                    for (key in pins.keys()) {
                        val pin = pins.optJSONObject(key) ?: continue
                        if (pin.optString("id") == pinId) return pin
                    }
                }
                if (pinId == null) {
                    pins.keys().asSequence()
                        .mapNotNull { pins.optJSONObject(it) }
                        .firstOrNull { hasMedia(it) }
                        ?.let { return it }
                }
            }
            deepFindPin(state, pinId)?.let { return it }
        }
        for (payload in relayPayloads(html)) {
            deepFindPin(payload, pinId)?.let { return it }
        }
        return null
    }

    fun findBoard(html: String, slug: String?, user: String?): JSONObject? {
        initialState(html)?.let { state ->
            val boards = state.optJSONObject("boards")
            if (boards != null) {
                for (key in boards.keys()) {
                    val board = boards.optJSONObject(key) ?: continue
                    if (matchesBoard(board, slug, user)) return board
                }
                if (boards.length() > 0) {
                    boards.keys().asSequence().mapNotNull { boards.optJSONObject(it) }
                        .firstOrNull { it.has("name") && it.has("pin_count") }
                        ?.let { return it }
                }
            }
            deepFindBoard(state, slug, user)?.let { return it }
        }
        for (payload in relayPayloads(html)) {
            deepFindBoard(payload, slug, user)?.let { return it }
        }
        return null
    }

    fun pinsFromState(html: String, boardId: String?): List<JSONObject> {
        val state = initialState(html) ?: return emptyList()
        val pins = state.optJSONObject("pins") ?: return emptyList()
        val byId = LinkedHashMap<String, JSONObject>()
        for (key in pins.keys()) {
            val pin = pins.optJSONObject(key) ?: continue
            if (!hasMedia(pin)) continue
            byId[key] = pin
            pin.stringOrNull("id")?.let { byId[it] = pin }
        }

        val ordered = mutableListOf<JSONObject>()
        val feeds = state.optJSONObject("feeds")
        if (feeds != null) {
            val feedKey = feeds.keys().asSequence().firstOrNull {
                it.startsWith("boardfeed:") && (boardId == null || it.endsWith(boardId))
            }
            if (feedKey != null) {
                val feed = feeds.optJSONArray(feedKey)
                if (feed != null) {
                    for (i in 0 until feed.length()) {
                        val ref = feed.optJSONObject(i) ?: continue
                        val id = ref.stringOrNull("id") ?: continue
                        byId[id]?.let { pin ->
                            if (ordered.none { it.optString("id") == pin.optString("id") }) ordered.add(pin)
                        }
                    }
                }
            }
        }
        if (ordered.isEmpty()) {
            val seen = mutableSetOf<String>()
            byId.values.forEach { pin ->
                val id = pin.optString("id")
                if (id.isBlank() || seen.add(id)) ordered.add(pin)
            }
        }
        return ordered
    }

    fun findAllPins(html: String): List<JSONObject> {
        val result = mutableListOf<JSONObject>()
        val seen = mutableSetOf<String>()
        fun visit(value: Any?, depth: Int) {
            if (depth > 25) return
            when (value) {
                is JSONObject -> {
                    if (hasMedia(value)) {
                        val id = value.stringOrNull("id") ?: value.stringOrNull("entityId")
                        if (id != null && seen.add(id)) result.add(value)
                    }
                    for (key in value.keys()) visit(value.opt(key), depth + 1)
                }
                is JSONArray -> for (i in 0 until value.length()) visit(value.opt(i), depth + 1)
            }
        }
        for (payload in relayPayloads(html)) visit(payload, 0)
        if (result.isEmpty()) visit(initialState(html), 0)
        return result
    }

    fun meta(html: String): Map<String, String?> {
        fun find(property: String): String? {
            val re = Regex(
                """<meta[^>]+(?:property|name)=["']${Regex.escape(property)}["'][^>]+content=["']([^"']*)["']""",
                RegexOption.IGNORE_CASE,
            )
            return re.find(html)?.groupValues?.getOrNull(1)
                ?: Regex(
                    """<meta[^>]+content=["']([^"']*)["'][^>]+(?:property|name)=["']${Regex.escape(property)}["']""",
                    RegexOption.IGNORE_CASE,
                ).find(html)?.groupValues?.getOrNull(1)
        }
        return mapOf(
            "image" to find("og:image"),
            "video" to find("og:video"),
            "title" to find("og:title"),
            "description" to find("og:description"),
        )
    }

    private fun parseScript(regex: Regex, html: String): JSONObject? {
        val match = regex.find(html) ?: return null
        val raw = match.groupValues.getOrNull(1)?.trim() ?: return null
        if (raw.isEmpty()) return null
        return runCatching { JSONObject(raw) }.getOrNull()
    }

    private fun extractJsonObject(text: String, start: Int): String? {
        if (start >= text.length || text[start] != '{') return null
        var depth = 0
        var inString = false
        var escaped = false
        for (i in start until text.length) {
            val c = text[i]
            if (inString) {
                when {
                    escaped -> escaped = false
                    c == '\\' -> escaped = true
                    c == '"' -> inString = false
                }
                continue
            }
            when (c) {
                '"' -> inString = true
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return text.substring(start, i + 1)
                }
            }
        }
        return null
    }

    private fun hasMedia(pin: JSONObject): Boolean {
        val images = pin.optJSONObject("images")
        if (images != null && images.length() > 0) return true
        if (pin.optJSONObject("videos") != null) return true
        if (pin.optJSONObject("story_pin_data") != null) return true
        if (pin.optJSONObject("carousel_data") != null) return true
        return false
    }

    private fun matchesBoard(board: JSONObject, slug: String?, user: String?): Boolean {
        if (slug == null) return false
        val url = board.optString("url").trim('/').lowercase()
        val wanted = "$user/$slug".lowercase().trim('/')
        if (url == wanted || url.endsWith("/$wanted")) return true
        if (board.optString("slug").equals(slug, true)) {
            val owner = board.optJSONObject("owner")?.optString("username")
            return user == null || owner.equals(user, true)
        }
        return false
    }

    private fun deepFindPin(root: Any?, pinId: String?): JSONObject? {
        var fallback: JSONObject? = null
        fun visit(value: Any?, depth: Int) {
            if (depth > 30 || value == null) return
            when (value) {
                is JSONObject -> {
                    val id = value.stringOrNull("id") ?: value.stringOrNull("entityId")
                    if (hasMedia(value)) {
                        if (pinId != null && id == pinId) {
                            fallback = value
                            return
                        }
                        if (fallback == null && value.optJSONObject("images")?.optJSONObject("orig") != null) {
                            fallback = value
                        }
                    }
                    for (key in value.keys()) {
                        visit(value.opt(key), depth + 1)
                        if (pinId != null && fallback?.optString("id") == pinId) return
                    }
                }
                is JSONArray -> for (i in 0 until value.length()) visit(value.opt(i), depth + 1)
            }
        }
        visit(root, 0)
        return fallback
    }

    private fun deepFindBoard(root: Any?, slug: String?, user: String?): JSONObject? {
        var fallback: JSONObject? = null
        fun visit(value: Any?, depth: Int) {
            if (depth > 30 || value == null) return
            when (value) {
                is JSONObject -> {
                    if (value.has("pin_count") && value.has("name") && value.has("id")) {
                        if (matchesBoard(value, slug, user)) {
                            fallback = value
                            return
                        }
                        if (fallback == null) fallback = value
                    }
                    for (key in value.keys()) visit(value.opt(key), depth + 1)
                }
                is JSONArray -> for (i in 0 until value.length()) visit(value.opt(i), depth + 1)
            }
        }
        visit(root, 0)
        return fallback
    }
}
