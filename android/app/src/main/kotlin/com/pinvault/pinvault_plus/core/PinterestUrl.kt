package com.pinvault.pinvault_plus.core

import java.net.URLDecoder
import java.util.Locale

sealed interface PinterestTarget {
    val url: String

    data class Pin(val id: String, override val url: String) : PinterestTarget
    data class Board(
        val user: String,
        val slug: String,
        override val url: String,
    ) : PinterestTarget
    data class Section(
        val user: String,
        val slug: String,
        val section: String,
        override val url: String,
    ) : PinterestTarget
    data class Short(val code: String, override val url: String) : PinterestTarget
}

object PinterestUrl {
    private val urlRegex = Regex("""https?://[^\s<>"']+""", RegexOption.IGNORE_CASE)
    private val pinItRegex = Regex("""^(?:https?://)?(?:www\.)?pin\.it/([A-Za-z0-9]+)""", RegexOption.IGNORE_CASE)
    private val pinterestRegex = Regex(
        """^(?:https?://)?(?:[a-z]{2,3}\.)?(?:www\.)?pinterest\.[a-z.]+/(.*)$""",
        RegexOption.IGNORE_CASE,
    )
    private val numericId = Regex("""^\d{5,30}$""")

    private val reserved = setOf(
        "pin", "search", "ideas", "explore", "today", "settings", "notifications",
        "business", "news", "discover", "videos", "topics", "categories", "resource",
        "url_shortener", "login", "signup", "about", "careers", "help", "privacy",
        "terms", "developers", "docs", "api", "boards", "sections", "pins",
        "followers", "following", "_created", "_saved", "shop", "gift", "download",
    )

    fun extract(input: String?): String? {
        val raw = input?.trim().orEmpty()
        if (raw.isEmpty()) return null
        if (numericId.matches(raw)) return raw
        urlRegex.find(raw)?.value?.let { return it.trimEnd('.', ',', ';', ')', ']', '}') }
        if (pinItRegex.containsMatchIn(raw) || pinterestRegex.containsMatchIn(raw)) {
            return raw.trimEnd('.', ',', ';', ')', ']', '}')
        }
        return null
    }

    fun parse(input: String?): PinterestTarget? {
        val raw = extract(input) ?: return null
        if (numericId.matches(raw)) {
            return PinterestTarget.Pin(raw, "https://www.pinterest.com/pin/$raw/")
        }

        pinItRegex.find(raw)?.let { m ->
            val code = m.groupValues[1]
            return PinterestTarget.Short(code, "https://pin.it/$code")
        }

        val path = pinterestRegex.find(raw)?.groupValues?.getOrNull(1)
            ?.substringBefore('#')
            ?.substringBefore('?')
            ?.trim('/')
            ?: return null
        if (path.isBlank()) return null

        val parts = path.split('/').filter { it.isNotBlank() }.map {
            runCatching { URLDecoder.decode(it, "UTF-8") }.getOrDefault(it)
        }
        if (parts.isEmpty()) return null

        if (parts[0].equals("pin", true) && parts.size >= 2) {
            val id = parts[1]
            if (id.isBlank()) return null
            return PinterestTarget.Pin(id, "https://www.pinterest.com/pin/$id/")
        }

        val user = parts[0]
        if (user.lowercase(Locale.ROOT) in reserved) return null
        if (parts.size < 2) return null

        val slug = parts[1]
        if (slug.lowercase(Locale.ROOT) in reserved) return null

        return if (parts.size >= 3 && parts[2].lowercase(Locale.ROOT) !in reserved) {
            val section = parts[2]
            PinterestTarget.Section(
                user = user,
                slug = slug,
                section = section,
                url = "https://www.pinterest.com/$user/$slug/$section/",
            )
        } else {
            PinterestTarget.Board(
                user = user,
                slug = slug,
                url = "https://www.pinterest.com/$user/$slug/",
            )
        }
    }

    fun networkOf(input: String?): String {
        val value = input?.lowercase(Locale.ROOT).orEmpty()
        return when {
            value.contains("pinterest.") || value.contains("pin.it") -> "pinterest"
            value.contains("tiktok.") -> "tiktok"
            value.contains("twitter.") || value.contains("x.com") -> "x"
            value.contains("youtube.") || value.contains("youtu.be") -> "youtube"
            value.contains("facebook.") || value.contains("fb.watch") -> "facebook"
            value.contains("instagram.") -> "instagram"
            else -> "unknown"
        }
    }
}
