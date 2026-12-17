package com.pinvault.pinvault_plus

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import androidx.annotation.NonNull
import com.pinvault.pinvault_plus.core.CookieStore
import com.pinvault.pinvault_plus.core.DownloadManager
import com.pinvault.pinvault_plus.core.DownloadOptions
import com.pinvault.pinvault_plus.core.PinterestApi
import com.pinvault.pinvault_plus.core.TikTokApi
import com.pinvault.pinvault_plus.core.VideoEngine
import com.pinvault.pinvault_plus.core.YouTubeApi
import com.pinvault.pinvault_plus.core.YouTubeDownloadOptions
import com.pinvault.pinvault_plus.core.PinMedia
import com.pinvault.pinvault_plus.core.PinvaultException
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

class PinvaultBridge(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val api = PinterestApi()
    private val eventBus = EventBus()
    private val downloads = DownloadManager(
        context = activity.applicationContext,
        api = api,
        emit = eventBus::send,
    )
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private var lastUri: Uri? = null
    private var lastMime: String = "image/*"
    private var cookieResult: MethodChannel.Result? = null

    fun attach() {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    fun onSharedText(text: String) {
        eventBus.send(mapOf("type" to "shared", "text" to text))
    }

    override fun onMethodCall(@NonNull call: MethodCall, @NonNull result: MethodChannel.Result) {
        when (call.method) {
            "preview" -> preview(call, result)
            "download" -> download(call, result)
            "downloadSelection" -> downloadSelection(call, result)
            "youtubePreview" -> youtubePreview(call, result)
            "youtubeDownload" -> youtubeDownload(call, result)
            "youtubeSession" -> result.success(
                CookieStore.info(activity.applicationContext, "youtube"),
            )
            "connectYouTube" -> connectYouTube(result)
            "clearYouTubeSession" -> {
                CookieStore.clear(activity.applicationContext, "youtube")
                val info = CookieStore.info(activity.applicationContext, "youtube")
                eventBus.send(mapOf("type" to "youtubeSession", "session" to info))
                result.success(info)
            }
            "tiktokPreview" -> tiktokPreview(call, result)
            "tiktokDownload" -> tiktokDownload(call, result)
            "cancel" -> {
                call.argument<String>("jobId")?.let { downloads.cancel(it) }
                result.success(true)
            }
            "cancelAll" -> {
                downloads.cancelAll()
                result.success(true)
            }
            "consumeSharedText" -> result.success(activity.consumeSharedText())
            "openGallery" -> result.success(openGallery())
            "getSettings" -> result.success(loadSettings())
            "saveSettings" -> {
                val values = call.arguments as? Map<*, *>
                result.success(saveSettings(values))
            }
            "engineStatus" -> result.success(
                mapOf(
                    "ready" to VideoEngine.isReady,
                    "error" to VideoEngine.lastError,
                    "version" to VideoEngine.version(activity),
                    "bundledVersion" to VideoEngine.BUNDLED_YTDLP_VERSION,
                ),
            )
            "initEngine" -> {
                mainScope.launch {
                    try {
                        VideoEngine.ensureInitialized(activity.applicationContext)
                        result.success(true)
                    } catch (e: Throwable) {
                        val msg = e.message?.takeIf { it.isNotBlank() } ?: e.toString()
                        result.error("init_failed", msg, null)
                    }
                }
            }
            "updateEngine" -> updateEngine(result)
            "relatedPins" -> relatedPins(call, result)
            "pinPreview" -> pinPreview(call, result)
            else -> result.notImplemented()
        }
    }

    private fun preview(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de Pinterest.", null)
            return
        }
        val quality = call.argument<String>("imageQuality") ?: "orig"
        mainScope.launch {
            try {
                val resolved = api.resolve(url, previewLimit = 36, imageQuality = quality)
                Log.i(
                    "Pinvault",
                    "preview ${resolved.kind} items=${resolved.items.size} total=${resolved.total} url=$url",
                )
                result.success(resolved.toMap())
            } catch (e: Throwable) {
                Log.w("Pinvault", "preview failed: ${e.message}", e)
                result.error("preview_failed", e.message ?: "No pude analizar el enlace.", null)
            }
        }
    }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de Pinterest.", null)
            return
        }
        val options = DownloadOptions.fromMap(call.arguments as? Map<*, *>)
        val selectedIds = call.argument<List<*>>("pinIds")
            ?.mapNotNull { it?.toString()?.trim() }
            ?.filter { it.isNotEmpty() }
            .orEmpty()
        withStoragePermission(result) {
            try {
                result.success(downloads.start(url, options, selectedIds))
            } catch (e: Throwable) {
                result.error("download_failed", e.message ?: "No pude iniciar la descarga.", null)
            }
        }
    }

    private fun downloadSelection(call: MethodCall, result: MethodChannel.Result) {
        val pinIds = call.argument<List<*>>("pinIds")
            ?.mapNotNull { it?.toString()?.trim() }
            ?.filter { it.isNotEmpty() }
            .orEmpty()
        if (pinIds.isEmpty()) {
            result.error("empty_selection", "Selecciona al menos un pin para descargar.", null)
            return
        }
        val options = DownloadOptions.fromMap(call.arguments as? Map<*, *>)
        val title = call.argument<String>("title")?.trim()?.takeIf { it.isNotEmpty() }
        withStoragePermission(result) {
            try {
                result.success(downloads.startSelection(pinIds, options, title))
            } catch (e: Throwable) {
                result.error("download_failed", e.message ?: "No pude iniciar la descarga.", null)
            }
        }
    }

    private fun youtubePreview(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de YouTube.", null)
            return
        }
        mainScope.launch {
            try {
                val info = YouTubeApi.resolve(activity.applicationContext, url)
                Log.i(
                    "Pinvault",
                    "youtube ${info.id} '${info.title}' video=${info.videoQualities.size} audio=${info.audioQualities.size}",
                )
                result.success(info.toMap())
            } catch (e: Throwable) {
                Log.w("Pinvault", "youtube preview failed: ${e.message}", e)
                result.error(
                    "youtube_failed",
                    e.message ?: "No pude analizar ese video de YouTube.",
                    null,
                )
            }
        }
    }

    private fun connectYouTube(result: MethodChannel.Result) {
        if (cookieResult != null) {
            result.error("busy", "Ya hay una conexión de YouTube abierta.", null)
            return
        }
        cookieResult = result
        try {
            activity.startActivityForResult(
                Intent(activity, YouTubeLoginActivity::class.java),
                YouTubeLoginActivity.REQUEST_CODE,
            )
        } catch (e: Throwable) {
            cookieResult = null
            result.error("login_failed", e.message ?: "No pude abrir el navegador.", null)
        }
    }

    /**
     * La actividad de login escribe las cookies en CookieStore; aquí sólo
     * devolvemos el estado a Flutter y avisamos por el EventChannel.
     */
    fun onLoginActivityResult(requestCode: Int, resultCode: Int) {
        if (requestCode != YouTubeLoginActivity.REQUEST_CODE) return
        val pending = cookieResult ?: return
        cookieResult = null
        val info = CookieStore.info(activity.applicationContext, "youtube")
        eventBus.send(mapOf("type" to "youtubeSession", "session" to info))
        pending.success(info)
    }

    private fun youtubeDownload(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de YouTube.", null)
            return
        }
        val options = YouTubeDownloadOptions.fromMap(call.arguments as? Map<*, *>)
        withStoragePermission(result) {
            try {
                result.success(downloads.startYouTube(url, options))
            } catch (e: Throwable) {
                result.error("download_failed", e.message ?: "No pude iniciar la descarga.", null)
            }
        }
    }

    private fun tiktokPreview(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de TikTok.", null)
            return
        }
        mainScope.launch {
            try {
                val info = TikTokApi.resolve(activity.applicationContext, url)
                Log.i(
                    "Pinvault",
                    "tiktok ${info.id} '${info.title}' video=${info.videoQualities.size} audio=${info.audioQualities.size}",
                )
                result.success(info.toMap())
            } catch (e: Throwable) {
                Log.w("Pinvault", "tiktok preview failed: ${e.message}", e)
                result.error(
                    "tiktok_failed",
                    e.message ?: "No pude analizar ese video de TikTok.",
                    null,
                )
            }
        }
    }

    private fun tiktokDownload(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")?.trim()
        if (url.isNullOrBlank()) {
            result.error("bad_url", "Pega un enlace de TikTok.", null)
            return
        }
        val options = YouTubeDownloadOptions.fromMap(call.arguments as? Map<*, *>)
        withStoragePermission(result) {
            try {
                result.success(downloads.startTikTok(url, options))
            } catch (e: Throwable) {
                result.error("download_failed", e.message ?: "No pude iniciar la descarga.", null)
            }
        }
    }

    private fun updateEngine(result: MethodChannel.Result) {
        mainScope.launch {
            try {
                val version = VideoEngine.update(activity.applicationContext) { status ->
                    eventBus.send(
                        mapOf(
                            "type" to "engine",
                            "state" to "updating",
                            "message" to status,
                        ),
                    )
                }
                eventBus.send(
                    mapOf(
                        "type" to "engine",
                        "state" to "ready",
                        "message" to null,
                    ),
                )
                result.success(mapOf("version" to version))
            } catch (e: Throwable) {
                Log.w("Pinvault", "engine update failed: ${e.message}", e)
                eventBus.send(
                    mapOf(
                        "type" to "engine",
                        "state" to "idle",
                        "message" to (e.message ?: "No pude actualizar yt-dlp."),
                    ),
                )
                result.error(
                    "update_failed",
                    e.message ?: "No pude actualizar yt-dlp.",
                    null,
                )
            }
        }
    }

    private fun relatedPins(call: MethodCall, result: MethodChannel.Result) {
        val pinId = call.argument<String>("pinId")?.trim()
        val limit = (call.argument<Number>("limit")?.toInt() ?: 20).coerceIn(1, 100)
        if (pinId.isNullOrBlank()) {
            result.error("bad_pin", "ID de pin requerido.", null)
            return
        }
        mainScope.launch {
            try {
                val pins = api.relatedPins(pinId, maxItems = limit)
                val items = pins
                    .filter { (it.optString("id").ifBlank { it.optString("entityId") }) != pinId }
                    .mapNotNull { pin ->
                        val direct = runCatching { api.toPinMedia(pin, "orig") }.getOrNull()
                            ?.takeIf { it.files.isNotEmpty() }
                        val media = direct ?: run {
                            val id = pin.optString("id").ifBlank { pin.optString("entityId") }
                            if (id.isBlank()) return@run null
                            runCatching { api.toPinMedia(api.pin(id), "orig") }
                                .getOrNull()
                                ?.takeIf { it.files.isNotEmpty() }
                        }
                        media?.toPreviewMap()
                    }
                    .take(limit)
                result.success(items)
            } catch (e: Throwable) {
                Log.w("Pinvault", "relatedPins failed: ${e.message}", e)
                result.error("related_failed", e.message ?: "No pude obtener pines relacionados.", null)
            }
        }
    }

    private fun pinPreview(call: MethodCall, result: MethodChannel.Result) {
        val pinId = call.argument<String>("pinId")?.trim()
        if (pinId.isNullOrBlank()) {
            result.error("bad_pin", "ID de pin requerido.", null)
            return
        }
        mainScope.launch {
            try {
                val media = runCatching {
                    api.cachedPin(pinId)?.let { api.toPinMedia(it, "orig") }
                }.getOrNull()?.takeIf { it.files.isNotEmpty() }
                    ?: runCatching { api.toPinMedia(api.pin(pinId), "orig") }.getOrNull()
                        ?.takeIf { it.files.isNotEmpty() }
                    ?: runCatching {
                        api.resolve(
                            "https://www.pinterest.com/pin/$pinId/",
                            previewLimit = 1,
                            imageQuality = "orig",
                        ).items.firstOrNull()
                    }.getOrNull()
                    ?: throw PinvaultException("No pude abrir ese pin relacionado.")
                result.success(api.pinTarget(media).toMap())
            } catch (e: Throwable) {
                Log.w("Pinvault", "pinPreview failed: ${e.message}", e)
                result.error("pin_failed", e.message ?: "No pude abrir ese pin relacionado.", null)
            }
        }
    }

    private fun withStoragePermission(
        result: MethodChannel.Result,
        action: () -> Unit,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            activity.ensureStoragePermission { granted ->
                if (granted) {
                    action()
                } else {
                    result.error(
                        "permission",
                        "Necesito permiso de almacenamiento para guardar en la galería.",
                        null,
                    )
                }
            }
        } else {
            action()
        }
    }

    private fun openGallery(): Boolean {
        return try {
            val last = downloads.lastMedia()
            val uri = last?.first ?: lastUri ?: MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val mime = last?.second ?: lastMime
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun loadSettings(): Map<String, Any?> {
        val prefs = activity.getSharedPreferences("pinvault", 0)
        return mapOf(
            "folder" to prefs.getString("folder", "Pinvault+"),
            "maxItems" to prefs.getInt("maxItems", 200),
            "includeVideos" to prefs.getBoolean("includeVideos", true),
            "imageQuality" to prefs.getString("imageQuality", "orig"),
            "themeMode" to prefs.getString("themeMode", "dark"),
        )
    }

    private fun saveSettings(values: Map<*, *>?): Boolean {
        val prefs = activity.getSharedPreferences("pinvault", 0).edit()
        (values?.get("folder") as? String)?.let { prefs.putString("folder", it) }
        (values?.get("maxItems") as? Number)?.let { prefs.putInt("maxItems", it.toInt()) }
        (values?.get("includeVideos") as? Boolean)?.let { prefs.putBoolean("includeVideos", it) }
        (values?.get("imageQuality") as? String)?.let { prefs.putString("imageQuality", it) }
        (values?.get("themeMode") as? String)?.let { prefs.putString("themeMode", it) }
        return prefs.commit()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventBus.setSink(events)
    }

    override fun onCancel(arguments: Any?) {
        eventBus.clearSink()
    }

    private class EventBus {
        private val handler = Handler(Looper.getMainLooper())
        private val pending = ArrayDeque<Map<String, Any?>>()
        private var sink: EventChannel.EventSink? = null

        @Synchronized
        fun setSink(value: EventChannel.EventSink?) {
            sink = value
            if (value != null) {
                while (pending.isNotEmpty()) {
                    value.success(pending.removeFirst())
                }
            }
        }

        @Synchronized
        fun clearSink() {
            sink = null
        }

        fun send(event: Map<String, Any?>) {
            handler.post {
                synchronized(this) {
                    val current = sink
                    if (current == null) {
                        pending.addLast(event)
                        while (pending.size > 40) pending.removeFirst()
                    } else {
                        current.success(event)
                    }
                }
            }
        }
    }

    companion object {
        const val METHOD_CHANNEL = "pinvault/core"
        const val EVENT_CHANNEL = "pinvault/events"
    }
}
