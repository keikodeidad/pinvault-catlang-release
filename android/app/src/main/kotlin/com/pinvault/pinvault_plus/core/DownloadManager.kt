package com.pinvault.pinvault_plus.core

import android.content.Context
import android.net.Uri
import android.util.Log
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.Collections
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.roundToInt

class DownloadManager(
    private val context: Context,
    private val api: PinterestApi,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val saver = MediaStoreSaver(context)
    private val jobs = ConcurrentHashMap<String, JobRuntime>()
    private val imagePermits = Semaphore(4)
    private val videoMutex = Mutex()
    private val http: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(120, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    @Volatile
    private var lastSavedUri: Uri? = null

    @Volatile
    private var lastSavedMime: String = "image/*"

    private companion object {
        const val TAG = "PinvaultDl"
    }

    fun start(
        url: String,
        options: DownloadOptions,
        selectedIds: List<String> = emptyList(),
    ): String {
        val id = "job_" + UUID.randomUUID().toString().take(8)
        // Los IDs seleccionados pueden venir como argumento o incrustados en
        // la URL (formato antiguo: ?selected=id1,id2,id3).
        val explicit = selectedIds.map { it.trim() }.filter { it.isNotEmpty() }
        val selected = if (explicit.isNotEmpty()) explicit.toSet() else parseSelectedIds(url)
        val cleanUrl = stripSelectedParam(url)
        val effective = if (selected.isNotEmpty()) {
            // La selección explícita manda: si el usuario marcó un video, se descarga.
            options.copy(includeVideos = true)
        } else {
            options
        }
        val runtime = JobRuntime(id, cleanUrl, effective, selectedPinIds = selected)
        jobs[id] = runtime
        Log.i(TAG, "start $id url=$cleanUrl max=${options.maxItems} videos=${options.includeVideos} selected=${selected.size}")
        emitJob(runtime, force = true)
        runtime.job = scope.launch {
            runJob(runtime)
        }
        return id
    }

    /**
     * Descarga una lista explícita de pins (por ejemplo los marcados en
     * "Pines relacionados") sin depender de resolver un tablero o un único pin.
     */
    fun startSelection(
        pinIds: List<String>,
        options: DownloadOptions,
        title: String? = null,
    ): String {
        val ids = pinIds.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        if (ids.isEmpty()) {
            throw PinvaultException("Selecciona al menos un pin para descargar.")
        }
        val id = "job_" + UUID.randomUUID().toString().take(8)
        // Al seleccionar pines concretos (incluidos videos) siempre respetamos
        // la selección, aunque el usuario tenga "incluir videos" desactivado.
        val effective = options.copy(includeVideos = true)
        val runtime = JobRuntime(
            id = id,
            url = "",
            options = effective,
            selectedPinIds = ids.toSet(),
        )
        jobs[id] = runtime
        Log.i(TAG, "start selection $id pins=${ids.size} title=${title.orEmpty()}")
        emitJob(runtime, force = true)
        runtime.job = scope.launch {
            runSelectionJob(runtime, ids, title)
        }
        return id
    }

    private fun parseSelectedIds(url: String): Set<String> {
        try {
            val uri = android.net.Uri.parse(url)
            val selected = uri.getQueryParameter("selected")
            if (selected != null && selected.isNotBlank()) {
                return selected.split(',').filter { it.isNotBlank() }.toSet()
            }
        } catch (_: Throwable) {}
        return emptySet()
    }

    private fun stripSelectedParam(url: String): String {
        try {
            val uri = android.net.Uri.parse(url)
            if (uri.getQueryParameter("selected") != null) {
                val builder = uri.buildUpon()
                builder.clearQuery()
                uri.queryParameterNames.forEach { name ->
                    if (name != "selected") {
                        uri.getQueryParameter(name)?.let { builder.appendQueryParameter(name, it) }
                    }
                }
                return builder.build().toString()
            }
        } catch (_: Throwable) {}
        return url
    }

    fun startYouTube(url: String, options: YouTubeDownloadOptions): String {
        val id = "job_" + UUID.randomUUID().toString().take(8)
        val runtime = JobRuntime(
            id = id,
            url = url,
            options = DownloadOptions(folder = options.folder),
            network = "youtube",
        )
        jobs[id] = runtime
        Log.i(TAG, "start youtube $id mode=${options.mode} height=${options.height}")
        emitJob(runtime, force = true)
        runtime.job = scope.launch {
            runYouTubeJob(runtime, options)
        }
        return id
    }

    fun startTikTok(url: String, options: YouTubeDownloadOptions): String {
        val id = "job_" + UUID.randomUUID().toString().take(8)
        val runtime = JobRuntime(
            id = id,
            url = url,
            options = DownloadOptions(folder = options.folder),
            network = "tiktok",
        )
        jobs[id] = runtime
        Log.i(TAG, "start tiktok $id mode=${options.mode} height=${options.height}")
        emitJob(runtime, force = true)
        runtime.job = scope.launch {
            runTikTokJob(runtime, options)
        }
        return id
    }

    fun lastMedia(): Pair<Uri, String>? {
        val uri = lastSavedUri ?: return null
        return uri to lastSavedMime
    }

    fun cancel(jobId: String) {
        val runtime = jobs[jobId] ?: return
        runtime.activeVideoIds.forEach { VideoEngine.cancel(it) }
        runtime.cancelled = true
        runtime.job?.cancel()
        runtime.status = "cancelled"
        runtime.finishedAt = System.currentTimeMillis()
        emitJob(runtime, force = true)
    }

    fun cancelAll() {
        jobs.keys.forEach { cancel(it) }
    }

    fun snapshot(jobId: String): Map<String, Any?>? = jobs[jobId]?.let { snapshot(it) }

    private suspend fun runJob(runtime: JobRuntime) {
        executeJob(runtime) {
            update(runtime) {
                status = "resolving"
                title = "Analizando enlace…"
                current = null
            }
            api.resolve(
                runtime.url,
                previewLimit = runtime.options.maxItems,
                imageQuality = runtime.options.imageQuality,
            )
        }
    }

    private suspend fun runSelectionJob(
        runtime: JobRuntime,
        pinIds: List<String>,
        title: String?,
    ) {
        executeJob(runtime) {
            val jobTitle = title?.takeIf { it.isNotBlank() } ?: "Pines seleccionados"
            update(runtime) {
                status = "resolving"
                this.title = jobTitle
                current = "Cargando pines seleccionados…"
            }
            val items = mutableListOf<PinMedia>()
            for ((index, pinId) in pinIds.withIndex()) {
                if (runtime.cancelled) break
                update(runtime) {
                    current = "Cargando pin ${index + 1}/${pinIds.size}…"
                }
                val media = runCatching {
                    api.cachedPin(pinId)?.let { api.toPinMedia(it, runtime.options.imageQuality) }
                }.getOrNull()?.takeIf { it.files.isNotEmpty() }
                    ?: runCatching {
                        api.toPinMedia(api.pin(pinId), runtime.options.imageQuality)
                    }.getOrNull()?.takeIf { it.files.isNotEmpty() }
                    ?: runCatching {
                        api.resolve(
                            "https://www.pinterest.com/pin/$pinId/",
                            previewLimit = 1,
                            imageQuality = runtime.options.imageQuality,
                        ).items.firstOrNull()
                    }.getOrNull()
                if (media != null && media.files.isNotEmpty()) {
                    items.add(media)
                } else {
                    Log.w(TAG, "selection pin $pinId could not be resolved")
                }
            }
            if (items.isEmpty()) {
                throw PinvaultException("No pude cargar los pines seleccionados.")
            }
            ResolvedTarget(
                network = "pinterest",
                kind = TargetKind.PIN,
                title = jobTitle,
                subtitle = null,
                cover = items.firstOrNull()?.thumbnail,
                total = items.size,
                items = items,
                sourceUrl = "https://www.pinterest.com/",
                boardName = null,
            )
        }
    }

    private suspend fun executeJob(
        runtime: JobRuntime,
        resolve: suspend () -> ResolvedTarget,
    ) {
        try {
            val resolved = resolve()
            update(runtime) {
                kind = resolved.kind.name.lowercase()
                title = resolved.title
                total = resolved.total
                status = "downloading"
                folder = resolved.boardName ?: runtime.options.folder
            }
            Log.i(
                TAG,
                "resolved ${resolved.kind} '${resolved.title}' " +
                    "items=${resolved.items.size} total=${resolved.total}",
            )

            val tasks = buildTasks(runtime, resolved)
            if (tasks.isEmpty()) {
                throw PinvaultException("No encontré imágenes o videos descargables en ese enlace.")
            }
            Log.i(TAG, "tasks=${tasks.size} (images=${tasks.count { it.file.type == MediaType.IMAGE }} videos=${tasks.count { it.file.type == MediaType.VIDEO }})")
            update(runtime) {
                total = tasks.size
                completed.set(0)
                failed.set(0)
                current = "Iniciando descarga…"
            }

            coroutineScope {
                tasks.map { task ->
                    async {
                        if (task.file.type == MediaType.IMAGE) {
                            imagePermits.withPermit { downloadOne(runtime, task, resolved) }
                        } else {
                            downloadOne(runtime, task, resolved)
                        }
                    }
                }.awaitAll()
            }

            val finalStatus = when {
                runtime.cancelled -> "cancelled"
                runtime.completed.get() > 0 -> "completed"
                else -> "failed"
            }
            update(runtime, force = true) {
                status = finalStatus
                current = null
                currentProgress = 0f
                finishedAt = System.currentTimeMillis()
                if (finalStatus == "failed" && error == null) {
                    error = "No se pudo descargar ningún archivo."
                }
            }
            if (finalStatus == "completed") {
                emit(mapOf("type" to "toast", "message" to "Descarga terminada: ${runtime.completed} archivos"))
            }
        } catch (e: CancellationException) {
            runtime.cancelled = true
            update(runtime, force = true) {
                status = "cancelled"
                current = null
                finishedAt = System.currentTimeMillis()
            }
        } catch (e: Throwable) {
            Log.e(TAG, "job failed: ${e.message}", e)
            update(runtime, force = true) {
                status = "failed"
                error = e.message ?: "Error desconocido"
                current = null
                finishedAt = System.currentTimeMillis()
            }
        }
    }

    private suspend fun runYouTubeJob(
        runtime: JobRuntime,
        options: YouTubeDownloadOptions,
    ) {
        try {
            update(runtime) {
                status = "resolving"
                title = "Analizando YouTube…"
                current = null
                currentProgress = 0f
            }
            val video = YouTubeApi.resolve(context, runtime.url) { status ->
                update(runtime) { current = status }
            }
            if (video.isLive) {
                throw PinvaultException(
                    "Los directos y estrenos no se pueden descargar. Espera a que termine el video.",
                )
            }
            if (!options.isAudio && video.videoQualities.isEmpty()) {
                throw PinvaultException("YouTube no publicó formatos de video para este enlace.")
            }
            if (options.isAudio && video.audioQualities.isEmpty() && options.mp3Bitrate <= 0) {
                throw PinvaultException("YouTube no publicó pistas de audio para este enlace.")
            }

            update(runtime) {
                kind = options.mode
                title = video.title
                total = 1
                status = "downloading"
                folder = options.folder
                current = if (options.isAudio) "Preparando audio…" else "Preparando video…"
            }

            val processId = UUID.randomUUID().toString().take(8)
            runtime.activeVideoIds.add(processId)
            val workDir = File(cacheDir(), "pinvault_youtube")
            val cookiesFile = YouTubeApi.activeCookies(context, "youtube")

            // Mismo orden que la vista previa: el primer intento reutiliza el
            // cliente que resolvió la preview (así los format_id coinciden).
            val attempts = linkedSetOf<String?>().apply {
                when {
                    options.client == null -> Unit
                    options.client == "default" -> add(null)
                    else -> add(options.client)
                }
                addAll(YouTubeApi.clientAttempts(cookiesFile != null))
            }.toList()

            var file: File? = null
            var lastError: Throwable? = null
            var attempt = 0
            downloadLoop@ for (client in attempts) {
                if (runtime.cancelled) break
                val label = client ?: "predeterminado"
                // Si el cliente de respaldo no tiene el format_id exacto,
                // reintentamos con la altura/mejor pista disponible.
                val formatIds = if (options.isAudio) {
                    listOf(options.audioFormatId, null)
                } else {
                    listOf(options.formatId, null)
                }.distinct()
                for (formatId in formatIds) {
                    if (runtime.cancelled) break@downloadLoop
                    attempt++
                    try {
                        update(runtime) {
                            current = if (formatId == null && options.formatId != null) {
                                "Ajustando calidad con cliente $label…"
                            } else {
                                "Descargando con cliente $label…"
                            }
                        }
                        file = VideoEngine.downloadYouTube(
                            context = context,
                            url = video.sourceUrl,
                            workDir = workDir,
                            baseName = "${runtime.id}_${processId}_$attempt",
                            mode = options.mode,
                            height = options.height,
                            formatId = if (options.isAudio) options.formatId else formatId,
                            audioFormatId = if (options.isAudio) formatId else options.audioFormatId,
                            mp3Bitrate = options.mp3Bitrate,
                            processId = processId,
                            onProgress = { pct, line ->
                                update(runtime) {
                                    if (pct >= 0) {
                                        currentProgress = (pct / 100f).coerceIn(0f, 1f)
                                    } else if (line.isNotBlank() && !line.startsWith("[")) {
                                        current = line.take(90)
                                    }
                                }
                            },
                            onStatus = { status ->
                                update(runtime) { current = status }
                            },
                            youtubeClient = client,
                            cookiesFile = cookiesFile,
                        )
                        lastError = null
                        break@downloadLoop
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Throwable) {
                        lastError = e
                        val message = e.message ?: e.toString()
                        Log.w(TAG, "client $label format=$formatId failed: $message")
                        val formatMissing =
                            "requested format is not available" in message.lowercase()
                        if (formatMissing && formatId != null) {
                            // Probar la siguiente opción (calidad automática).
                            continue
                        }
                        if (YouTubeApi.isFatal(message) || !YouTubeApi.isRetryable(message)) {
                            throw e
                        }
                    }
                }
            }

            if (runtime.cancelled) return
            val downloaded = file ?: throw (
                lastError ?: PinvaultException("Ningún cliente de YouTube pudo descargar el video.")
                )

            val ext = downloaded.extension.lowercase().ifBlank {
                if (options.isAudio) "m4a" else "mp4"
            }
            val isAudio = options.isAudio
            val mime = MediaStoreSaver.mimeFor(ext, isVideo = !isAudio, isAudio = isAudio)
            val saved = saver.save(
                source = downloaded,
                fileName = youtubeFileName(video, options, ext),
                mime = mime,
                isVideo = !isAudio,
                folder = options.folder,
                subfolder = null,
                isAudio = isAudio,
            )
            downloaded.delete()
            lastSavedUri = saved.uri
            lastSavedMime = saved.mime

            runtime.completed.incrementAndGet()
            runtime.bytes.addAndGet(saved.bytes.coerceAtLeast(0))
            runtime.addItem(
                mapOf(
                    "id" to video.id,
                    "title" to video.title.take(80),
                    "type" to if (isAudio) "audio" else "video",
                    "file" to saved.displayPath.substringAfterLast('/'),
                    "path" to saved.displayPath,
                    "uri" to saved.uri.toString(),
                    "status" to "ok",
                ),
            )
            update(runtime, force = true) {
                status = "completed"
                current = null
                currentProgress = 1f
                finishedAt = System.currentTimeMillis()
            }
            val destination = if (isAudio) "Music" else "Movies"
            emit(
                mapOf(
                    "type" to "toast",
                    "message" to "${if (isAudio) "Audio" else "Video"} guardado en $destination/${options.folder}",
                ),
            )
        } catch (e: CancellationException) {
            runtime.cancelled = true
            cleanupYouTubeWork(runtime.id)
            update(runtime, force = true) {
                status = "cancelled"
                current = null
                finishedAt = System.currentTimeMillis()
            }
        } catch (e: Throwable) {
            Log.e(TAG, "youtube job failed: ${e.message}", e)
            cleanupYouTubeWork(runtime.id)
            update(runtime, force = true) {
                status = "failed"
                error = YouTubeApi.friendlyMessage(e.message)
                current = null
                finishedAt = System.currentTimeMillis()
            }
        }
    }

    private suspend fun runTikTokJob(
        runtime: JobRuntime,
        options: YouTubeDownloadOptions,
    ) {
        val workDir = File(cacheDir(), "pinvault_tiktok")
        try {
            update(runtime) {
                status = "resolving"
                title = "Analizando TikTok…"
                current = null
                currentProgress = 0f
            }
            val video = TikTokApi.resolve(context, runtime.url) { status ->
                update(runtime) { current = status }
            }
            if (video.isLive) {
                throw PinvaultException("Los directos de TikTok no se pueden descargar.")
            }
            val isAudio = options.isAudio
            if (!isAudio && video.videoQualities.isEmpty()) {
                throw PinvaultException("TikTok no publicó formatos de video para este enlace.")
            }

            update(runtime) {
                kind = options.mode
                title = video.title
                total = 1
                status = "downloading"
                folder = options.folder
                current = if (isAudio) "Preparando audio…" else "Preparando video…"
            }

            val processId = UUID.randomUUID().toString().take(8)
            runtime.activeVideoIds.add(processId)
            val cookiesFile = CookieStore.existingFile(context, "tiktok")

            val selectedQuality = when {
                options.formatId != null -> video.videoQualities.firstOrNull {
                    it.formatId == options.formatId
                }
                options.height > 0 -> video.videoQualities.firstOrNull {
                    it.height == options.height
                }
                else -> video.videoQualities.firstOrNull()
            }

            var file: File? = null
            var lastError: Throwable? = null
            val exactFormats = if (isAudio) {
                listOf(options.audioFormatId?.takeIf { it != "best" }, null)
            } else {
                listOf(options.formatId, null)
            }.distinct()
            var attempt = 0
            downloadLoop@ for (formatId in exactFormats) {
                if (runtime.cancelled) break
                attempt++
                try {
                    update(runtime) {
                        current = if (isAudio) "Descargando audio…" else "Descargando video…"
                    }
                    file = VideoEngine.downloadYouTube(
                        context = context,
                        url = video.sourceUrl,
                        workDir = workDir,
                        baseName = "${runtime.id}_${processId}_$attempt",
                        mode = options.mode,
                        height = options.height,
                        formatId = if (isAudio) null else formatId,
                        audioFormatId = if (isAudio) formatId else null,
                        mp3Bitrate = options.mp3Bitrate,
                        processId = processId,
                        onProgress = { pct, line ->
                            update(runtime) {
                                if (pct >= 0) {
                                    currentProgress = (pct / 100f).coerceIn(0f, 1f)
                                } else if (line.isNotBlank() && !line.startsWith("[")) {
                                    current = line.take(90)
                                }
                            }
                        },
                        onStatus = { status ->
                            update(runtime) { current = status }
                        },
                        youtubeClient = null,
                        cookiesFile = cookiesFile,
                        muxedOnly = !isAudio && formatId != null &&
                            selectedQuality?.formatId == formatId &&
                            selectedQuality.muxed,
                        // En TikTok el audio suelto suele ser la pista completa
                        // de la canción; extraer del MP4 da el audio real del video.
                        audioSource = if (isAudio) "b[ext=mp4]/b/ba" else null,
                    )
                    lastError = null
                    break@downloadLoop
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Throwable) {
                    lastError = e
                    val message = e.message ?: e.toString()
                    Log.w(TAG, "tiktok format=$formatId failed: $message")
                    if (formatId != null && "requested format is not available" in message.lowercase()) {
                        continue
                    }
                    throw e
                }
            }

            if (runtime.cancelled) return
            val downloaded = file ?: throw (
                lastError ?: PinvaultException("No pude descargar el video de TikTok.")
                )

            val ext = downloaded.extension.lowercase().ifBlank {
                if (isAudio) "m4a" else "mp4"
            }
            val mime = MediaStoreSaver.mimeFor(ext, isVideo = !isAudio, isAudio = isAudio)
            val saved = saver.save(
                source = downloaded,
                fileName = tiktokFileName(video, options, ext),
                mime = mime,
                isVideo = !isAudio,
                folder = options.folder,
                subfolder = null,
                isAudio = isAudio,
            )
            downloaded.delete()
            lastSavedUri = saved.uri
            lastSavedMime = saved.mime

            runtime.completed.incrementAndGet()
            runtime.bytes.addAndGet(saved.bytes.coerceAtLeast(0))
            runtime.addItem(
                mapOf(
                    "id" to video.id,
                    "title" to video.title.take(80),
                    "type" to if (isAudio) "audio" else "video",
                    "file" to saved.displayPath.substringAfterLast('/'),
                    "path" to saved.displayPath,
                    "uri" to saved.uri.toString(),
                    "status" to "ok",
                ),
            )
            update(runtime, force = true) {
                status = "completed"
                current = null
                currentProgress = 1f
                finishedAt = System.currentTimeMillis()
            }
            val destination = if (isAudio) "Music" else "Movies"
            emit(
                mapOf(
                    "type" to "toast",
                    "message" to "${if (isAudio) "Audio" else "Video"} guardado en $destination/${options.folder}",
                ),
            )
        } catch (e: CancellationException) {
            runtime.cancelled = true
            cleanupVideoWork(runtime.id, workDir)
            update(runtime, force = true) {
                status = "cancelled"
                current = null
                currentProgress = 0f
                finishedAt = System.currentTimeMillis()
            }
        } catch (e: Throwable) {
            Log.e(TAG, "tiktok job failed: ${e.message}", e)
            cleanupVideoWork(runtime.id, workDir)
            update(runtime, force = true) {
                status = "failed"
                error = TikTokApi.friendlyMessage(e.message)
                current = null
                currentProgress = 0f
                finishedAt = System.currentTimeMillis()
            }
        }
    }

    private fun cleanupVideoWork(prefix: String, dir: File) {
        dir.listFiles { file ->
            file.name.startsWith("${prefix}_") || file.name.startsWith("$prefix.")
        }?.forEach { file ->
            runCatching { file.delete() }
        }
    }

    private fun tiktokFileName(
        video: YouTubeVideoInfo,
        options: YouTubeDownloadOptions,
        extension: String,
    ): String {
        val slug = video.title
            .replace(Regex("""[^\p{L}\p{N}]+"""), "_")
            .trim('_')
            .take(56)
            .ifBlank {
                video.author.orEmpty()
                    .replace(Regex("""[^\p{L}\p{N}]+"""), "_")
                    .trim('_')
                    .take(32)
            }
            .ifBlank { "tiktok" }
        val id = video.id
            .filter { it.isLetterOrDigit() }
            .take(19)
            .ifBlank { "tiktok" }
        val suffix = when {
            options.isAudio && options.mp3Bitrate > 0 -> "_${options.mp3Bitrate}kbps"
            options.isAudio -> "_audio"
            options.height > 0 -> "_${options.height}p"
            else -> "_best"
        }
        return "${slug}_$id$suffix.${extension}"
    }

    private fun cleanupYouTubeWork(prefix: String) {
        val dir = File(cacheDir(), "pinvault_youtube")
        dir.listFiles { file ->
            file.name.startsWith("${prefix}_") || file.name.startsWith("$prefix.")
        }?.forEach { file ->
            runCatching { file.delete() }
        }
    }

    private fun youtubeFileName(
        video: YouTubeVideoInfo,
        options: YouTubeDownloadOptions,
        extension: String,
    ): String {
        val slug = video.title
            .replace(Regex("""[^\p{L}\p{N}]+"""), "_")
            .trim('_')
            .take(56)
            .ifBlank { "youtube" }
        val id = video.id
            .filter { it.isLetterOrDigit() || it == '-' || it == '_' }
            .take(11)
            .ifBlank { "video" }
        val suffix = when {
            options.isAudio && options.mp3Bitrate > 0 -> "_${options.mp3Bitrate}kbps"
            options.isAudio -> "_audio"
            options.height > 0 -> "_${options.height}p"
            else -> "_best"
        }
        return "${slug}_$id$suffix.$extension"
    }

    private suspend fun buildTasks(runtime: JobRuntime, resolved: ResolvedTarget): List<DownloadTask> {
        val tasks = mutableListOf<DownloadTask>()
        
        // Filtrar por pines seleccionados si se especificaron
        val selectedIds = runtime.selectedPinIds
        val filteredItems = if (selectedIds.isNotEmpty()) {
            resolved.items.filter { pin -> selectedIds.contains(pin.id) }
        } else {
            resolved.items
        }
        
        for (pin in filteredItems) {
            var files = pin.files
            if (files.isEmpty() && !pin.id.isNullOrBlank()) {
                val detailed = runCatching { api.pin(pin.id) }.getOrNull()
                if (detailed != null) {
                    files = api.toPinMedia(detailed, runtime.options.imageQuality).files
                }
            }
            files.forEachIndexed { index, file ->
                if (file.type == MediaType.VIDEO && !runtime.options.includeVideos) return@forEachIndexed
                tasks.add(DownloadTask(pin, file, index))
            }
        }
        return tasks
    }

    private suspend fun downloadOne(
        runtime: JobRuntime,
        task: DownloadTask,
        resolved: ResolvedTarget,
    ) {
        if (runtime.cancelled) return
        val jobContext = currentCoroutineContext()
        try {
            jobContext.ensureActive()
            val label = task.pin.title.ifBlank { "Pin ${task.pin.id}" }
            update(runtime) {
                current = label.take(80)
                currentProgress = 0f
            }

            val media = task.file
            val subfolder = if (resolved.kind == TargetKind.BOARD || resolved.kind == TargetKind.SECTION) {
                resolved.boardName
            } else {
                null
            }
            val fileName = fileNameFor(task)
            val saved: SavedMedia

            if (media.type == MediaType.VIDEO) {
                if (media.hls) {
                    saved = downloadHls(runtime, task, fileName, subfolder)
                } else {
                    val temp = tempFileFor(runtime, task, media)
                    httpDownload(media.url, temp) { done, total ->
                        update(runtime) {
                            currentProgress = if (total > 0) (done.toFloat() / total).coerceIn(0f, 1f) else 0f
                        }
                    }
                    saved = saver.save(
                        source = temp,
                        fileName = fileName,
                        mime = MediaStoreSaver.mimeFor(media.extension, true),
                        isVideo = true,
                        folder = runtime.options.folder,
                        subfolder = subfolder,
                    )
                    temp.delete()
                }
            } else {
                val temp = tempFileFor(runtime, task, media)
                val url = applyQuality(media.url, runtime.options.imageQuality)
                httpDownload(url, temp) { done, total ->
                    update(runtime) {
                        currentProgress = if (total > 0) (done.toFloat() / total).coerceIn(0f, 1f) else 0f
                    }
                }
                saved = saver.save(
                    source = temp,
                    fileName = fileName,
                    mime = MediaStoreSaver.mimeFor(media.extension, false),
                    isVideo = false,
                    folder = runtime.options.folder,
                    subfolder = subfolder,
                )
                temp.delete()
            }

            lastSavedUri = saved.uri
            lastSavedMime = saved.mime
            runtime.completed.incrementAndGet()
            runtime.bytes.addAndGet(saved.bytes.coerceAtLeast(0))
            Log.i(TAG, "saved ${saved.displayPath} (${saved.bytes} bytes)")
            runtime.addItem(
                mapOf(
                    "id" to task.pin.id,
                    "title" to task.pin.title.take(80),
                    "type" to if (media.type == MediaType.VIDEO) "video" else "image",
                    "file" to saved.displayPath.substringAfterLast('/'),
                    "path" to saved.displayPath,
                    "uri" to saved.uri.toString(),
                    "status" to "ok",
                ),
            )
            update(runtime, force = true) {
                currentProgress = 1f
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            Log.w(TAG, "item failed pin=${task.pin.id} url=${task.file.url.take(150)}: ${e.message}")
            runtime.failed.incrementAndGet()
            runtime.addItem(
                mapOf(
                    "id" to task.pin.id,
                    "title" to task.pin.title.take(80),
                    "type" to if (task.file.type == MediaType.VIDEO) "video" else "image",
                    "status" to "error",
                    "error" to (e.message ?: "Error desconocido"),
                ),
            )
            update(runtime) {
                error = e.message
            }
        }
    }

    private suspend fun downloadHls(
        runtime: JobRuntime,
        task: DownloadTask,
        fileName: String,
        subfolder: String?,
    ): SavedMedia {
        val workDir = File(cacheDir(), "pinvault_video")
        runtime.activeVideoIds.add(task.processId)
        Log.i(TAG, "yt-dlp start pin=${task.pin.id} url=${task.file.url.take(90)}")
        val file = try {
            videoMutex.withLock {
                VideoEngine.download(
                    context = context,
                    url = task.file.url,
                    workDir = workDir,
                    baseName = "${runtime.id}_${task.processId}",
                    processId = task.processId,
                    onProgress = { pct, line ->
                        update(runtime) {
                            if (pct >= 0) {
                                currentProgress = (pct / 100f).coerceIn(0f, 1f)
                            } else if (line.isNotBlank()) {
                                current = line.take(80)
                            }
                        }
                    },
                    onStatus = { status ->
                        update(runtime) { current = status }
                    },
                )
            }
        } finally {
            runtime.activeVideoIds.remove(task.processId)
        }
        val ext = VideoEngine.videoExtension(file)
        Log.i(TAG, "yt-dlp done ${file.name} (${file.length()} bytes)")
        val finalName = fileName.substringBeforeLast('.') + "." + ext
        val saved = saver.save(
            source = file,
            fileName = finalName,
            mime = MediaStoreSaver.mimeFor(ext, true),
            isVideo = true,
            folder = runtime.options.folder,
            subfolder = subfolder,
        )
        file.delete()
        return saved
    }

    private suspend fun httpDownload(
        url: String,
        dest: File,
        onProgress: (Long, Long) -> Unit,
    ) {
        var lastError: PinvaultException? = null
        var currentUrl = url
        for (attempt in 0 until 3) {
            if (attempt > 0) {
                dest.delete()
                delay(400L * attempt)
            }
            try {
                httpDownloadOnce(currentUrl, dest, onProgress)
                return
            } catch (e: PinvaultException) {
                val msg = e.message.orEmpty()
                // Algunos pines no tienen "originals" público (403) pero sí 736x.
                if (attempt == 0 &&
                    msg.contains("403") &&
                    currentUrl.contains("/originals/")
                ) {
                    currentUrl = currentUrl.replace("/originals/", "/736x/")
                    Log.w(TAG, "http originals 403, probando 736x: ${currentUrl.take(100)}")
                    lastError = e
                    continue
                }
                val transient = msg.contains("respondió 403") ||
                    msg.contains("respondió 429") ||
                    Regex("""respondió 5\d\d""").containsMatchIn(msg)
                if (!transient) throw e
                Log.w(TAG, "http retry ${attempt + 1}/3 for ${currentUrl.take(100)}: $msg")
                lastError = e
            }
        }
        dest.delete()
        throw lastError ?: PinvaultException("No pude descargar el archivo.")
    }

    private suspend fun httpDownloadOnce(
        url: String,
        dest: File,
        onProgress: (Long, Long) -> Unit,
    ) {
        dest.parentFile?.mkdirs()
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", PinterestApi.USER_AGENT)
            .header("Referer", "https://www.pinterest.com/")
            .header("Accept", "image/avif,image/webp,image/apng,image/*,video/*,*/*;q=0.8")
            .build()
        try {
            http.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    throw PinvaultException("El servidor de medios respondió ${response.code}.")
                }
                val body = response.body ?: throw PinvaultException("Respuesta vacía del servidor.")
                val contentType = body.contentType()?.toString().orEmpty()
                if (contentType.startsWith("text/html")) {
                    throw PinvaultException("Pinterest devolvió una página en lugar del archivo.")
                }
                val total = body.contentLength()
                body.byteStream().use { input ->
                    dest.outputStream().use { output ->
                        val buffer = ByteArray(128 * 1024)
                        var done = 0L
                        var lastReport = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            done += read
                            val now = System.currentTimeMillis()
                            if (now - lastReport > 250) {
                                lastReport = now
                                onProgress(done, total)
                            }
                        }
                        onProgress(done, if (total > 0) total else done)
                    }
                }
            }
        } catch (e: IOException) {
            dest.delete()
            throw PinvaultException("No pude descargar el archivo: ${e.message}")
        }
        if (!dest.exists() || dest.length() <= 0) {
            dest.delete()
            throw PinvaultException("El archivo descargado quedó vacío.")
        }
    }

    private fun applyQuality(url: String, quality: String): String {
        if (quality == "orig") return url
        val segment = when (quality) {
            "736" -> "736x"
            "474" -> "474x"
            else -> return url
        }
        return url
            .replace("/originals/", "/$segment/")
            .replace(Regex("""/\d+x/"""), "/$segment/")
    }

    private fun fileNameFor(task: DownloadTask): String {
        val slug = task.pin.title
            .replace(Regex("""[^\p{L}\p{N}]+"""), "_")
            .trim('_')
            .take(48)
            .ifBlank { "pin" }
        val suffix = if (task.pin.files.size > 1) "_${task.index + 1}" else ""
        val id = task.pin.id.filter { it.isLetterOrDigit() }.take(10).ifBlank { "media" }
        return "${slug}_$id$suffix.${task.file.extension}"
    }

    private fun cacheDir(): File {
        val dir = File(context.cacheDir, "pinvault")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    /**
     * Los pines de Pinterest pueden compartir los primeros caracteres del id
     * (los nodos actuales empiezan por "e1_..."), así que el nombre temporal
     * debe incluir el proceso único de cada tarea, no solo el pin.
     */
    private fun tempFileFor(runtime: JobRuntime, task: DownloadTask, media: MediaFile): File {
        return File(
            cacheDir(),
            "dl_${runtime.id}_${task.processId}_${task.index}.${media.extension}",
        )
    }

    private fun snapshot(runtime: JobRuntime): Map<String, Any?> = synchronized(runtime) {
        mapOf(
            "id" to runtime.id,
            "url" to runtime.url,
            "network" to runtime.network,
            "kind" to runtime.kind,
            "title" to runtime.title,
            "status" to runtime.status,
            "total" to runtime.total,
            "completed" to runtime.completed.get(),
            "failed" to runtime.failed.get(),
            "bytes" to runtime.bytes.get(),
            "current" to runtime.current,
            "currentProgress" to runtime.currentProgress,
            "error" to runtime.error,
            "createdAt" to runtime.createdAt,
            "finishedAt" to runtime.finishedAt,
            "folder" to runtime.folder,
            "items" to runtime.items(),
        )
    }

    private fun emitJob(runtime: JobRuntime, force: Boolean = false) {
        val now = System.currentTimeMillis()
        synchronized(runtime) {
            if (!force && now - runtime.lastEmit < 180) return
            runtime.lastEmit = now
        }
        emit(mapOf("type" to "job", "job" to snapshot(runtime)))
    }

    private fun update(runtime: JobRuntime, force: Boolean = false, block: JobRuntime.() -> Unit) {
        synchronized(runtime) { runtime.block() }
        emitJob(runtime, force)
    }

    private class JobRuntime(
        val id: String,
        val url: String,
        val options: DownloadOptions,
        val network: String = "pinterest",
        val selectedPinIds: Set<String> = emptySet(),
    ) {
        var job: Job? = null
        var status: String = "queued"
        var kind: String = ""
        var title: String = "En cola"
        var total: Int = 0
        var current: String? = null
        var currentProgress: Float = 0f
        var error: String? = null
        var folder: String? = options.folder
        var createdAt: Long = System.currentTimeMillis()
        var finishedAt: Long? = null
        var lastEmit: Long = 0L
        var cancelled: Boolean = false
        val completed = AtomicLong(0)
        val failed = AtomicLong(0)
        val bytes = AtomicLong(0)
        val activeVideoIds = Collections.synchronizedSet(mutableSetOf<String>())
        private val itemList = Collections.synchronizedList(mutableListOf<Map<String, Any?>>())

        fun addItem(item: Map<String, Any?>) {
            itemList.add(item)
            while (itemList.size > 120) itemList.removeAt(0)
        }

        fun items(): List<Map<String, Any?>> = synchronized(itemList) { itemList.toList() }
    }

    private data class DownloadTask(
        val pin: PinMedia,
        val file: MediaFile,
        val index: Int,
    ) {
        val processId: String = UUID.randomUUID().toString().take(8)
    }
}
