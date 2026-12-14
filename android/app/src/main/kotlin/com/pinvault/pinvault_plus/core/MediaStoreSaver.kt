package com.pinvault.pinvault_plus.core

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileOutputStream

data class SavedMedia(
    val uri: Uri,
    val displayPath: String,
    val mime: String,
    val bytes: Long,
)

class MediaStoreSaver(private val context: Context) {

    fun save(
        source: File,
        fileName: String,
        mime: String,
        isVideo: Boolean,
        folder: String,
        subfolder: String?,
        isAudio: Boolean = false,
    ): SavedMedia {
        if (!source.exists() || source.length() <= 0) {
            throw PinvaultException("El archivo descargado está vacío.")
        }
        val safeFolder = sanitizeSegment(folder, "Pinvault+")
        val safeSub = subfolder?.let { sanitizeSegment(it, "") }?.takeIf { it.isNotBlank() }
        val baseDir = when {
            isAudio -> Environment.DIRECTORY_MUSIC
            isVideo -> Environment.DIRECTORY_MOVIES
            else -> Environment.DIRECTORY_PICTURES
        }
        val relative = buildString {
            append(baseDir)
            append('/').append(safeFolder)
            if (safeSub != null) append('/').append(safeSub)
        }
        val finalName = uniqueNameInMediaStore(fileName, mime, isVideo, isAudio, relative)

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveScoped(source, finalName, mime, isVideo, isAudio, relative)
        } else {
            saveLegacy(source, finalName, mime, isVideo, isAudio, relative)
        }
    }

    private fun saveScoped(
        source: File,
        fileName: String,
        mime: String,
        isVideo: Boolean,
        isAudio: Boolean,
        relative: String,
    ): SavedMedia {
        val resolver = context.contentResolver
        val collection = when {
            isAudio -> MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            isVideo -> MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            else -> MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relative)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            put(MediaStore.MediaColumns.DATE_ADDED, System.currentTimeMillis() / 1000)
        }
        val uri = resolver.insert(collection, values)
            ?: throw PinvaultException("No pude crear el archivo en la galería.")
        try {
            val output = resolver.openOutputStream(uri)
                ?: throw PinvaultException("No pude abrir el archivo de destino.")
            output.use { out -> source.inputStream().use { it.copyTo(out, 128 * 1024) } }
            val publish = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            resolver.update(uri, publish, null, null)
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw PinvaultException("No pude guardar en la galería: ${e.message}")
        }
        return SavedMedia(uri, "$relative/$fileName", mime, source.length())
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(
        source: File,
        fileName: String,
        mime: String,
        isVideo: Boolean,
        isAudio: Boolean,
        relative: String,
    ): SavedMedia {
        val base = Environment.getExternalStoragePublicDirectory(
            when {
                isAudio -> Environment.DIRECTORY_MUSIC
                isVideo -> Environment.DIRECTORY_MOVIES
                else -> Environment.DIRECTORY_PICTURES
            },
        )
        val subPath = relative.substringAfter('/', "")
        val dir = if (subPath.isBlank()) base else File(base, subPath)
        if (!dir.exists() && !dir.mkdirs()) {
            throw PinvaultException("No pude crear la carpeta ${dir.absolutePath}.")
        }
        val dest = uniqueFile(dir, fileName)
        try {
            source.inputStream().use { input ->
                FileOutputStream(dest).use { output -> input.copyTo(output, 128 * 1024) }
            }
        } catch (e: Exception) {
            runCatching { dest.delete() }
            throw PinvaultException("No pude guardar en la galería: ${e.message}")
        }
        MediaScannerConnection.scanFile(
            context,
            arrayOf(dest.absolutePath),
            arrayOf(mime),
            null,
        )
        return SavedMedia(Uri.fromFile(dest), "$relative/${dest.name}", mime, dest.length())
    }

    private fun uniqueNameInMediaStore(
        fileName: String,
        mime: String,
        isVideo: Boolean,
        isAudio: Boolean,
        relative: String,
    ): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // MediaStore permite nombres repetidos, pero evitamos confusión
            // comprobando la carpeta visible.
            val resolver = context.contentResolver
            val collection = when {
                isAudio -> MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                isVideo -> MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                else -> MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            }
            val selection = "${MediaStore.MediaColumns.DISPLAY_NAME}=? AND " +
                "${MediaStore.MediaColumns.RELATIVE_PATH}=?"
            val args = arrayOf(fileName, "$relative/")
            resolver.query(collection, arrayOf(MediaStore.MediaColumns._ID), selection, args, null)
                ?.use { cursor ->
                    if (cursor.count == 0) return fileName
                }
            val dot = fileName.lastIndexOf('.')
            val stem = if (dot > 0) fileName.substring(0, dot) else fileName
            val ext = if (dot > 0) fileName.substring(dot) else ""
            var index = 2
            while (index < 500) {
                val candidate = "${stem}_$index$ext"
                val exists = resolver.query(
                    collection,
                    arrayOf(MediaStore.MediaColumns._ID),
                    selection,
                    arrayOf(candidate, "$relative/"),
                    null,
                )?.use { it.count > 0 } ?: false
                if (!exists) return candidate
                index++
            }
        }
        return fileName
    }

    private fun uniqueFile(dir: File, fileName: String): File {
        var file = File(dir, fileName)
        if (!file.exists()) return file
        val dot = fileName.lastIndexOf('.')
        val stem = if (dot > 0) fileName.substring(0, dot) else fileName
        val ext = if (dot > 0) fileName.substring(dot) else ""
        var index = 2
        while (file.exists() && index < 500) {
            file = File(dir, "${stem}_$index$ext")
            index++
        }
        return file
    }

    private fun sanitizeSegment(value: String, fallback: String): String {
        val clean = value
            .replace(Regex("""[\\/:*?"<>|\p{Cntrl}]"""), " ")
            .replace(Regex("""\s+"""), " ")
            .trim()
            .trim('.')
            .take(60)
        return clean.ifBlank { fallback }
    }

    companion object {
        fun mimeFor(extension: String, isVideo: Boolean, isAudio: Boolean = false): String {
            return when (extension.lowercase()) {
                "jpg", "jpeg" -> "image/jpeg"
                "png" -> "image/png"
                "webp" -> "image/webp"
                "gif" -> "image/gif"
                "mp4", "m4v" -> if (isAudio) "audio/mp4" else "video/mp4"
                "m4a" -> "audio/mp4"
                "mp3" -> "audio/mpeg"
                "aac" -> "audio/aac"
                "opus" -> "audio/opus"
                "ogg", "oga" -> "audio/ogg"
                "flac" -> "audio/flac"
                "wav" -> "audio/wav"
                "webm" -> if (isVideo) "video/webm" else "audio/webm"
                "mkv" -> "video/x-matroska"
                "ts" -> "video/mp2t"
                "mov" -> "video/quicktime"
                else -> when {
                    isAudio -> "audio/mpeg"
                    isVideo -> "video/mp4"
                    else -> "image/jpeg"
                }
            }
        }
    }
}
