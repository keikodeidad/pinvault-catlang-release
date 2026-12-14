package com.pinvault.pinvault_plus

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import com.pinvault.pinvault_plus.core.CookieStore

/**
 * Navegador integrado para iniciar sesión en YouTube y capturar las cookies
 * que yt-dlp necesita (`--cookies`).
 *
 * Google suele bloquear el login dentro de un WebView si detecta el user-agent
 * "wv"; usamos un user-agent de Chrome normal y ofrecemos una vista de
 * escritorio como alternativa. Al pulsar "Listo" se guardan las cookies en
 * formato Netscape en el almacenamiento privado de la app.
 */
class YouTubeLoginActivity : Activity() {

    private lateinit var webView: WebView
    private lateinit var progress: ProgressBar
    private lateinit var hint: TextView
    private lateinit var desktopButton: Button
    private var desktopMode = false

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.parseColor("#0E1116")
        window.navigationBarColor = Color.parseColor("#0E1116")

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#0E1116"))
        }

        // Barra superior
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(8), dp(10), dp(8))
            setBackgroundColor(Color.parseColor("#151A22"))
        }
        val title = TextView(this).apply {
            text = "Conectar YouTube"
            setTextColor(Color.WHITE)
            textSize = 17f
            setTypeface(typeface, Typeface.BOLD)
        }
        topBar.addView(
            title,
            LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f),
        )
        val doneButton = Button(this).apply {
            text = "Listo"
            textSize = 14f
            isAllCaps = false
            setTextColor(Color.WHITE)
            backgroundTintList = ColorStateList.valueOf(Color.parseColor("#2E7D32"))
            setOnClickListener { finishWithCookies() }
        }
        topBar.addView(doneButton, LinearLayout.LayoutParams(dp(92), dp(42)))
        root.addView(topBar, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)

        // Progreso de carga
        progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            visibility = View.GONE
            progressTintList = ColorStateList.valueOf(Color.parseColor("#FF5252"))
        }
        root.addView(progress, LinearLayout.LayoutParams.MATCH_PARENT, dp(3))

        // WebView
        webView = WebView(this).apply {
            setBackgroundColor(Color.parseColor("#0E1116"))
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            @Suppress("DEPRECATION")
            settings.databaseEnabled = true
            settings.javaScriptCanOpenWindowsAutomatically = true
            settings.setSupportMultipleWindows(false)
            settings.useWideViewPort = true
            settings.loadWithOverviewMode = true
            settings.mediaPlaybackRequiresUserGesture = false
            settings.cacheMode = WebSettings.LOAD_DEFAULT
            settings.userAgentString = MOBILE_UA
            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(
                    view: WebView?,
                    request: WebResourceRequest?,
                ): Boolean {
                    val url = request?.url?.toString().orEmpty()
                    return !isNavigable(url)
                }

                @Suppress("DEPRECATION")
                override fun shouldOverrideUrlLoading(view: WebView?, url: String?): Boolean {
                    return !isNavigable(url.orEmpty())
                }
            }
            webChromeClient = object : WebChromeClient() {
                override fun onProgressChanged(view: WebView?, newProgress: Int) {
                    val bar = this@YouTubeLoginActivity.progress
                    if (newProgress >= 100) {
                        bar.visibility = View.GONE
                    } else {
                        bar.visibility = View.VISIBLE
                        bar.progress = newProgress
                    }
                }
            }
        }
        root.addView(
            webView,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ),
        )

        // Barra inferior
        val bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(14), dp(10), dp(14), dp(12))
            setBackgroundColor(Color.parseColor("#151A22"))
        }
        hint = TextView(this).apply {
            text = "Inicia sesión con tu cuenta de Google. Al terminar pulsa «Listo» " +
                "para guardar la sesión. La app no ve tu contraseña."
            setTextColor(Color.parseColor("#A8B0BC"))
            textSize = 12f
            setLineSpacing(0f, 1.15f)
        }
        bottomBar.addView(hint)
        val bottomRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(8), 0, 0)
        }
        desktopButton = Button(this).apply {
            text = "Vista escritorio"
            textSize = 13f
            isAllCaps = false
            setTextColor(Color.parseColor("#D7DEE8"))
            backgroundTintList = ColorStateList.valueOf(Color.parseColor("#2A313D"))
            setOnClickListener { toggleDesktopMode() }
        }
        bottomRow.addView(desktopButton, LinearLayout.LayoutParams(dp(150), dp(40)))
        val spacer = View(this)
        bottomRow.addView(spacer, LinearLayout.LayoutParams(0, 1, 1f))
        val clearButton = Button(this).apply {
            text = "Borrar sesión"
            textSize = 13f
            isAllCaps = false
            setTextColor(Color.parseColor("#FF8A80"))
            backgroundTintList = ColorStateList.valueOf(Color.parseColor("#2A313D"))
            setOnClickListener {
                CookieManager.getInstance().removeAllCookies(null)
                CookieManager.getInstance().flush()
                CookieStore.clear(applicationContext, "youtube")
                Toast.makeText(this@YouTubeLoginActivity, "Sesión borrada", Toast.LENGTH_SHORT).show()
                webView.reload()
            }
        }
        bottomRow.addView(clearButton, LinearLayout.LayoutParams(dp(122), dp(40)))
        bottomBar.addView(bottomRow)
        root.addView(bottomBar, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)

        setContentView(root)
        applySystemBarInsets(root)

        val cookies = CookieManager.getInstance()
        cookies.setAcceptCookie(true)
        cookies.setAcceptThirdPartyCookies(webView, true)

        val start = intent?.getStringExtra(EXTRA_START_URL)?.takeIf { it.isNotBlank() }
            ?: "https://m.youtube.com/"
        webView.loadUrl(start)
    }

    /**
     * Android 15+ dibuja el contenido detrás de las barras del sistema. Sin
     * este padding los botones de arriba/abajo quedan tapados por la barra de
     * estado y la de navegación.
     */
    private fun applySystemBarInsets(root: View) {
        root.setOnApplyWindowInsetsListener { view, insets ->
            val top: Int
            val bottom: Int
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
                val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
                top = bars.top
                bottom = bars.bottom
            } else {
                @Suppress("DEPRECATION")
                top = insets.systemWindowInsetTop
                @Suppress("DEPRECATION")
                bottom = insets.systemWindowInsetBottom
            }
            view.setPadding(0, top, 0, bottom)
            insets
        }
        root.requestApplyInsets()
    }

    private fun isNavigable(url: String): Boolean {
        if (url.isBlank()) return false
        val scheme = runCatching { Uri.parse(url).scheme?.lowercase() }.getOrNull()
        return scheme == "http" || scheme == "https" || scheme == "about"
    }

    private fun toggleDesktopMode() {
        desktopMode = !desktopMode
        webView.settings.userAgentString = if (desktopMode) DESKTOP_UA else MOBILE_UA
        desktopButton.text = if (desktopMode) "Vista móvil" else "Vista escritorio"
        hint.text = if (desktopMode) {
            "Modo escritorio: útil si Google no deja iniciar sesión en la vista móvil. " +
                "Inicia sesión y pulsa «Listo»."
        } else {
            "Inicia sesión con tu cuenta de Google. Al terminar pulsa «Listo» " +
                "para guardar la sesión. La app no ve tu contraseña."
        }
        webView.reload()
    }

    private fun finishWithCookies() {
        val manager = CookieManager.getInstance()
        manager.flush()
        val entries = collectCookies(manager)
        if (entries.isEmpty()) {
            Toast.makeText(
                this,
                "Todavía no hay cookies. Espera a que cargue YouTube e inténtalo de nuevo.",
                Toast.LENGTH_LONG,
            ).show()
            return
        }
        val loggedIn = entries.any { it.name in LOGIN_COOKIE_NAMES }
        CookieStore.save(applicationContext, "youtube", entries, loggedIn)
        setResult(
            if (loggedIn) RESULT_OK else RESULT_FIRST_USER,
            Intent().apply {
                putExtra("count", entries.size)
                putExtra("loggedIn", loggedIn)
            },
        )
        finish()
    }

    private fun collectCookies(manager: CookieManager): List<CookieStore.Entry> {
        val sources = listOf(
            "https://www.youtube.com" to ".youtube.com",
            "https://m.youtube.com" to ".youtube.com",
            "https://youtube.com" to ".youtube.com",
            "https://accounts.google.com" to ".google.com",
            "https://www.google.com" to ".google.com",
            "https://google.com" to ".google.com",
        )
        val seen = LinkedHashMap<String, CookieStore.Entry>()
        for ((url, domain) in sources) {
            val header = runCatching { manager.getCookie(url) }.getOrNull() ?: continue
            for (part in header.split(';')) {
                val pair = part.trim()
                val eq = pair.indexOf('=')
                if (eq <= 0) continue
                val name = pair.substring(0, eq).trim()
                val value = pair.substring(eq + 1).trim()
                if (name.isEmpty() || value.isEmpty()) continue
                // Las cookies __Host-/__Secure- con prefijo Host están atadas
                // al host exacto; al moverlas a .youtube.com no son válidas.
                if (name.startsWith("__Host-")) continue
                seen["$domain|$name"] = CookieStore.Entry(domain, name, value)
            }
        }
        return seen.values.toList()
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density + 0.5f).toInt()

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (::webView.isInitialized && webView.canGoBack()) {
            webView.goBack()
            return
        }
        setResult(RESULT_CANCELED)
        finish()
    }

    override fun onPause() {
        super.onPause()
        if (::webView.isInitialized) webView.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (::webView.isInitialized) webView.onResume()
    }

    override fun onDestroy() {
        if (::webView.isInitialized) {
            runCatching { webView.destroy() }
        }
        super.onDestroy()
    }

    companion object {
        const val REQUEST_CODE = 4201
        const val EXTRA_START_URL = "start_url"

        private const val MOBILE_UA =
            "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
        private const val DESKTOP_UA =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

        private val LOGIN_COOKIE_NAMES = setOf(
            "LOGIN_INFO",
            "SID",
            "HSID",
            "SSID",
            "APISID",
            "SAPISID",
            "__Secure-1PSID",
            "__Secure-3PSID",
            "__Secure-1PAPISID",
            "__Secure-3PAPISID",
        )
    }
}
