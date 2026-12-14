package com.pinvault.pinvault_plus

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import androidx.annotation.NonNull
import com.pinvault.pinvault_plus.core.DownloadManager
import com.pinvault.pinvault_plus.core.DownloadOptions
import com.pinvault.pinvault_plus.core.PinterestApi
import com.pinvault.pinvault_plus.core.VideoEngine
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
        val startJob = {
            try {
                val id = downloads.start(url, options)
                result.success(id)
            } catch (e: Throwable) {
                result.error("download_failed", e.message ?: "No pude iniciar la descarga.", null)
            }
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            activity.ensureStoragePermission { granted ->
                if (granted) {
                    startJob()
                } else {
                    result.error(
                        "permission",
                        "Necesito permiso de almacenamiento para guardar en la galería.",
                        null,
                    )
                }
            }
        } else {
            startJob()
        }
    }

    private fun openGallery(): Boolean {
        return try {
            val uri = lastUri ?: MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, lastMime)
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
