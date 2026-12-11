package com.pinvault.pinvault_plus.core

import org.json.JSONObject

enum class MediaType { IMAGE, VIDEO }

data class MediaFile(
    val url: String,
    val type: MediaType,
    val extension: String,
    val hls: Boolean = false,
    val width: Int = 0,
    val height: Int = 0,
)

data class PinMedia(
    val id: String,
    val title: String,
    val description: String?,
    val author: String?,
    val boardName: String?,
    val files: List<MediaFile>,
    val thumbnail: String?,
    val isVideo: Boolean,
    val sourceUrl: String?,
) {
    fun toPreviewMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "title" to title.ifBlank { "Pin sin título" },
        "thumbnail" to thumbnail,
        "type" to if (isVideo) "video" else "image",
        "mediaCount" to files.size,
        "author" to author,
        "board" to boardName,
    )
}

enum class TargetKind { PIN, BOARD, SECTION }

data class ResolvedTarget(
    val network: String,
    val kind: TargetKind,
    val title: String,
    val subtitle: String?,
    val cover: String?,
    val total: Int,
    val items: List<PinMedia>,
    val sourceUrl: String,
    val boardId: String? = null,
    val pinId: String? = null,
    val owner: String? = null,
    val boardName: String? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "network" to network,
        "kind" to kind.name.lowercase(),
        "title" to title,
        "subtitle" to subtitle,
        "cover" to cover,
        "total" to total,
        "items" to items.map { it.toPreviewMap() },
        "url" to sourceUrl,
        "boardId" to boardId,
        "pinId" to pinId,
        "owner" to owner,
        "boardName" to boardName,
    )
}

data class DownloadOptions(
    val folder: String = "Pinvault+",
    val maxItems: Int = 200,
    val includeVideos: Boolean = true,
    val imageQuality: String = "orig",
) {
    companion object {
        fun fromMap(map: Map<*, *>?): DownloadOptions {
            if (map == null) return DownloadOptions()
            return DownloadOptions(
                folder = (map["folder"] as? String)?.trim()?.ifBlank { "Pinvault+" } ?: "Pinvault+",
                maxItems = ((map["maxItems"] as? Number)?.toInt() ?: 200).coerceIn(1, 2000),
                includeVideos = map["includeVideos"] as? Boolean ?: true,
                imageQuality = (map["imageQuality"] as? String) ?: "orig",
            )
        }
    }
}

class PinvaultException(message: String) : Exception(message)

fun JSONObject.stringOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    return optString(key).takeIf { it.isNotBlank() && it != "null" }
}

fun JSONObject.intOrNull(key: String): Int? {
    if (!has(key) || isNull(key)) return null
    return optInt(key)
}
