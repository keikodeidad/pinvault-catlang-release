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

data class YouTubeDownloadOptions(
    val folder: String = "Pinvault+",
    val mode: String = "video",
    val height: Int = 0,
    val formatId: String? = null,
    val audioFormatId: String? = null,
    val mp3Bitrate: Int = 0,
    /** Cliente que resolvió la vista previa ("default", "web", "visionos"...). */
    val client: String? = null,
) {
    val isAudio: Boolean get() = mode == "audio"

    companion object {
        fun fromMap(map: Map<*, *>?): YouTubeDownloadOptions {
            if (map == null) return YouTubeDownloadOptions()
            val mode = (map["mode"] as? String)?.lowercase()?.takeIf { it == "audio" } ?: "video"
            return YouTubeDownloadOptions(
                folder = (map["folder"] as? String)?.trim()?.ifBlank { "Pinvault+" } ?: "Pinvault+",
                mode = mode,
                height = ((map["height"] as? Number)?.toInt() ?: 0).coerceIn(0, 4320),
                formatId = (map["formatId"] as? String)?.trim()?.takeIf { it.isNotBlank() },
                audioFormatId = (map["audioFormatId"] as? String)?.trim()?.takeIf { it.isNotBlank() },
                mp3Bitrate = ((map["mp3Bitrate"] as? Number)?.toInt() ?: 0).coerceIn(0, 320),
                client = (map["client"] as? String)?.trim()?.takeIf { it.isNotBlank() },
            )
        }
    }
}

data class YouTubeQuality(
    val height: Int,
    val width: Int,
    val videoHeight: Int,
    val fps: Double,
    val ext: String,
    val codec: String,
    val dynamicRange: String?,
    val bytes: Long,
    val formatId: String,
    val muxed: Boolean,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "height" to height,
        "width" to width,
        "videoHeight" to videoHeight,
        "fps" to fps,
        "ext" to ext,
        "codec" to codec,
        "dynamicRange" to dynamicRange,
        "bytes" to bytes,
        "formatId" to formatId,
        "muxed" to muxed,
    )
}

data class YouTubeAudioFormat(
    val formatId: String,
    val ext: String,
    val abr: Double,
    val codec: String,
    val bytes: Long,
    val label: String,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "formatId" to formatId,
        "ext" to ext,
        "abr" to abr,
        "codec" to codec,
        "bytes" to bytes,
        "label" to label,
    )
}

data class YouTubeVideoInfo(
    val id: String,
    val title: String,
    val author: String?,
    val thumbnail: String?,
    val duration: Int,
    val isLive: Boolean,
    val sourceUrl: String,
    val videoQualities: List<YouTubeQuality>,
    val audioQualities: List<YouTubeAudioFormat>,
    /** Cliente que resolvió los formatos: "default", "visionos", "web"... */
    val client: String? = null,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "network" to "youtube",
        "id" to id,
        "title" to title,
        "author" to author,
        "thumbnail" to thumbnail,
        "duration" to duration,
        "isLive" to isLive,
        "url" to sourceUrl,
        "client" to client,
        "videoQualities" to videoQualities.map { it.toMap() },
        "audioQualities" to audioQualities.map { it.toMap() },
    )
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
