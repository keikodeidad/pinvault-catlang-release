package com.pinvault.pinvault_plus.core

import android.content.Context
import android.util.Log
import java.io.File

/**
 * Guarda cookies de sesión en formato Netscape (cookies.txt) para pasarlas a
 * yt-dlp con `--cookies`.
 *
 * YouTube usa la sesión para evitar el bloqueo "Sign in to confirm you're not
 * a bot" y para videos con restricción de edad. El archivo vive en
 * `filesDir/cookies/<red>.txt`, dentro del almacenamiento privado de la app.
 */
object CookieStore {

    private const val PREFS = "pinvault"
    private const val TAG = "PinvaultCookies"

    data class Entry(
        val domain: String,
        val name: String,
        val value: String,
    )

    fun file(context: Context, network: String): File =
        File(File(context.applicationContext.filesDir, "cookies"), "${network.lowercase()}.txt")

    fun existingFile(context: Context, network: String = "youtube"): File? =
        file(context, network).takeIf { it.exists() && it.length() > 0L }

    fun has(context: Context, network: String = "youtube"): Boolean =
        existingFile(context, network) != null

    fun clear(context: Context, network: String = "youtube") {
        runCatching { file(context, network).delete() }
        prefs(context).edit()
            .remove("${network}CookiesAt")
            .remove("${network}CookiesLoggedIn")
            .remove("${network}CookiesCount")
            .apply()
    }

    fun info(context: Context, network: String = "youtube"): Map<String, Any?> {
        val exists = has(context, network)
        val count = if (exists) countLines(file(context, network)) else 0
        val prefs = prefs(context)
        return mapOf(
            "network" to network,
            "hasSession" to (exists && count > 0),
            "loggedIn" to prefs.getBoolean("${network}CookiesLoggedIn", false),
            "count" to count,
            "savedAt" to prefs.getLong("${network}CookiesAt", 0L),
        )
    }

    fun save(
        context: Context,
        network: String,
        entries: List<Entry>,
        loggedIn: Boolean,
    ): Map<String, Any?> {
        val clean = entries
            .filter { it.name.isNotBlank() && it.value.isNotBlank() }
            .filter { entry ->
                entry.name.none { it == '\t' || it == '\n' || it == '\r' } &&
                    entry.value.none { it == '\t' || it == '\n' || it == '\r' }
            }
            .distinctBy { "${it.domain.lowercase()}|${it.name}" }
        if (clean.isEmpty()) {
            clear(context, network)
            return info(context, network)
        }

        val dir = File(context.applicationContext.filesDir, "cookies")
        if (!dir.exists()) dir.mkdirs()
        val target = file(context, network)
        val temp = File(dir, "${network}.txt.tmp")
        // Caducidad lejana: las cookies de sesión de Netscape con 0 a veces se
        // descartan al recargar el jar. YouTube renueva las suyas igualmente.
        val expires = (System.currentTimeMillis() / 1000L) + 400L * 24 * 60 * 60
        val builder = StringBuilder("# Netscape HTTP Cookie File\n")
        builder.append("# Pinvault+ · sesión de ").append(network).append('\n')
        for (entry in clean) {
            val domain = entry.domain.trim().lowercase().trimEnd('.')
            val subdomains = if (domain.startsWith(".")) "TRUE" else "FALSE"
            builder.append(domain).append('\t')
                .append(subdomains).append('\t')
                .append('/').append('\t')
                .append("TRUE").append('\t')
                .append(expires).append('\t')
                .append(entry.name).append('\t')
                .append(entry.value).append('\n')
        }
        val content = builder.toString()
        temp.writeText(content, Charsets.UTF_8)
        if (target.exists()) target.delete()
        if (!temp.renameTo(target)) {
            target.writeText(content, Charsets.UTF_8)
            temp.delete()
        }

        prefs(context).edit()
            .putLong("${network}CookiesAt", System.currentTimeMillis())
            .putBoolean("${network}CookiesLoggedIn", loggedIn)
            .putInt("${network}CookiesCount", clean.size)
            .apply()
        Log.i(TAG, "saved ${clean.size} cookies for $network (loggedIn=$loggedIn)")
        return info(context, network)
    }

    private fun countLines(file: File): Int = runCatching {
        file.readLines().count { it.isNotBlank() && !it.startsWith("#") }
    }.getOrDefault(0)

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, 0)
}
