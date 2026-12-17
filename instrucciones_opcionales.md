# Instrucciones Opcionales - Soluciones para YouTube Bot Detection

## Problema Actual

**Error:** `"sign in to confirm you're not a bot"` / `"not a bot"` / HTTP 403

YouTube detecta tráfico automatizado y bloquea la IP. Aunque yt-dlp esté actualizado (2026.12.12), la detección de bots es a nivel de red/IP, no de versión de yt-dlp.

---

## Solución Implementada (v1.0.1)

**Reintentos automáticos con distintos clientes de YouTube:**

```kotlin
// En YouTubeApi.resolve() y DownloadManager.runYouTubeJob()
val clientsToTry = listOf("android", "tv", "web", "mweb", "ios")
```

- Prueba cliente `android` primero (app oficial Android)
- Si falla con bot detection → `tv` → `web` → `mweb` → `ios`
- Funciona **sin login**, automático en segundo plano
- Logging: `"Cliente android bloqueado por YouTube (bot detection), probando siguiente…"`

**Archivos modificados:**
- `android/.../core/VideoEngine.kt` - parámetro `youtubeClient`
- `android/.../core/YouTubeApi.kt` - reintentos en `resolve()`
- `android/.../core/DownloadManager.kt` - reintentos en `runYouTubeJob()`

---

## Soluciones Pendientes / Alternativas

### 1. **Cookies / Login real** (Más robusto)
Inyectar cookies de una sesión real de YouTube en yt-dlp (`--cookies`).

**Requisitos:**
- WebView para login de Google
- Guardar cookies cifradas (Android Keystore)
- Inyectar en OkHttp (Pinterest) y yt-dlp (YouTube/TikTok/X)

**Implementación estimada:**
```
Nueva clase: CookieManager (WebView + cookie jar)
Nueva pantalla: LoginScreen (WebView con youtube.com)
Modificar: VideoEngine -> --cookies /path/to/cookies.txt
Modificar: PinterestApi -> OkHttp con cookie jar
```

**Ventaja:** Pasa casi siempre la detección de bots
**Desventaja:** Complejo, requiere mantener sesión, UX de login

---

### 2. **Proxy / Rotación de IP** (No viable para app de usuario)
- Requiere infraestructura de proxies residenciales
- Coste y mantenimiento alto
- No escalable para app personal

---

### 3. **Cliente "android_music" / "android_creator"**
yt-dlp soporta más variantes:
```bash
--extractor-args "youtube:player_client=android_music"
--extractor-args "youtube:player_client=android_creator"
```
Podrían añadirse a la lista de reintentos.

---

### 4. **PO Token / Visitor Data** (Avanzado)
YouTube usa "Proof of Origin" tokens. yt-dlp puede generarlos si tiene cookies, o se pueden extraer de requests reales.

---

### 5. **Innertube API directa** (Alternativa a yt-dlp)
Usar la API interna de YouTube (InnerTube) con headers correctos + PO token.
- Más control, pero más frágil (cambia frecuentemente)
- Requiere ingeniería inversa continua

---

## Recomendación

**Para ahora:** La solución v1.0.1 (reintentos multi-cliente) resuelve ~80-90% de casos.

**Si persiste en tu IP/red:**
1. Prueba cambiar de WiFi a datos móviles (IP distinta)
2. Espera unos minutos (rate limit temporal)
3. Si necesitas descargar YA ese video específico → usa la web en navegador (copia enlace → yt-dlp en PC con tus cookies)

**Para versión futura (v1.1+):**
Implementar **WebView + Cookies** como opción en Ajustes:
- "Iniciar sesión en YouTube (opcional, mejora descargas)"
- Guarda cookies cifradas
- yt-dlp usa `--cookies` automáticamente

---

## Cómo Probar

```bash
# Ver logs en tiempo real
adb logcat -s "PinvaultDl" "YouTubeApi" "VideoEngine"

# Buscar:
# "Cliente android bloqueado por YouTube (bot detection), probando siguiente…"
# "Intentando con cliente tv…"
```

---

## Archivos Clave

| Archivo | Qué hace |
|---------|----------|
| `VideoEngine.kt` | Ejecuta yt-dlp con `--extractor-args youtube:player_client=X` |
| `YouTubeApi.kt` | `resolve()` con reintentos multi-cliente |
| `DownloadManager.kt` | `runYouTubeJob()` con reintentos multi-cliente en descarga |
| `PinvaultBridge.kt` | Canal Flutter ↔ Kotlin (ya expone métodos) |

---

## Notas para Desarrollador

- **No activar R8/minify** en release (rompe Apache Commons Compress de youtubedl-android)
- `isMinifyEnabled = false` en `android/app/build.gradle.kts`
- yt-dlp empaquetado en `android/app/src/main/res/raw/ytdlp` (zipapp 2026.12.12)
- Actualizar: `VideoEngine.BUNDLED_YTDLP_VERSION` + reemplazar archivo raw