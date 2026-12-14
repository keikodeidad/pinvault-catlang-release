# Pinvault+ — Arquitectura

Pinvault+ es una app Android para guardar contenido público de Pinterest y YouTube (más
adelante, TikTok y X/Twitter). La interfaz está hecha en **Flutter** y toda la lógica de red,
extracción y guardado vive en **Kotlin**, expuesta a Flutter con canales de plataforma.

```
┌──────────────────────────── Flutter (lib/) ────────────────────────────┐
│  main.dart → AppShell (NavigationBar + IndexedStack)                   │
│    ├─ PinterestScreen   analizador + vista previa + actividad          │
│    ├─ YoutubeScreen     enlace + video/audio + calidades (ruta propia) │
│    ├─ NetworksScreen    ventanas por red (Pinterest y YouTube activas) │
│    ├─ DownloadsScreen   cola, progreso, historial                      │
│    └─ SettingsScreen    carpeta, calidad, motor yt-dlp, tema           │
│                                                                        │
│  core/app_state.dart    estado global (ChangeNotifier)                 │
│  core/pinvault_core.dart MethodChannel + EventChannel                  │
└───────────────────────────────┬────────────────────────────────────────┘
                                │  MethodChannel  pinvault/core
                                │  EventChannel   pinvault/events
┌───────────────────────────────┴────────────────────────────────────────┐
│                         Kotlin (android/.../core)                      │
│  PinvaultBridge      métodos, eventos, permisos y ajustes              │
│  PinterestApi        recursos web públicos + fallback HTML             │
│  PinterestUrl        parser de pins, tableros, secciones y pin.it      │
│  PinterestHtml       estado incrustado (__PWS_INITIAL_PROPS__/relay)   │
│  YouTubeApi          valida Shorts/watch y normaliza formatos          │
│  DownloadManager     cola, concurrencia, progreso, cancelación         │
│  MediaStoreSaver     guardado scoped (Q+) y legado (<Q)                │
│  VideoEngine         yt-dlp + FFmpeg (HLS, YouTube, audio y update)    │
└────────────────────────────────────────────────────────────────────────┘
```

## Por qué Flutter + Kotlin

- Flutter da una UI consistente, animaciones y temas claros/oscuros sin duplicar pantallas.
- Kotlin/Android es necesario para **OkHttp**, **MediaStore**, **yt-dlp** y, más adelante,
  **WebView con cookies** y **burbuja flotante**. La app no usa plugins de terceros para
  descargar ni para guardar: todo es código propio y auditable.

## Flujo de una descarga

1. `PinterestScreen` recoge el enlace (pegado, compartido desde otra app o escrito).
2. `AppState.analyze` llama a `preview` en el canal nativo.
3. `PinterestApi.resolve` clasifica el enlace:
   - `pin.it/...` → `url_shortener/<code>/redirect/`.
   - `/pin/<id>/` → `PinResource` con `field_set_key=detailed`.
   - `/<usuario>/<tablero>/` → `BoardResource`, luego `BoardFeed` paginado.
   - `/<usuario>/<tablero>/<seccion>/` → `BoardSectionResource` + `BoardSectionPins`.
4. Cada pin se normaliza a `PinMedia` (imagen original, carrusel, story o video HLS).
5. Flutter muestra portada, miniaturas, tipo y total; el usuario descarga.
6. `download` crea un `JobRuntime` en `DownloadManager` y responde con el `jobId`.
7. El job vuelve a resolver el enlace (para no depender de la vista previa) y:
   - imágenes y MP4 directos → **OkHttp** con progreso por bytes;
   - `.m3u8` → **yt-dlp** (youtubedl-android) con FFmpeg para fusionar/remuxear.
8. `MediaStoreSaver` publica el archivo en `Pictures/Pinvault+` o `Movies/Pinvault+`
   (y una subcarpeta por tablero cuando aplica).
9. El progreso se emite por `EventChannel` como `{type: "job", job: {...}}`; Flutter
   reemplaza el job en el mapa y reconstruye solo lo necesario.

## Pinterest sin API oficial

La API v5 exige OAuth y no permite leer tableros de terceros. Se usan los mismos recursos
que la web pública (`https://www.pinterest.com/resource/<Resource>Resource/get/`), que
funcionan sin sesión para contenido público. Cabeceras relevantes:

```
X-Requested-With: XMLHttpRequest
X-Pinterest-AppState: active
X-Pinterest-PWS-Handler: www/[username].js
X-APP-VERSION: <leída de la home; por defecto a89153f>
Cookie: csrftoken=<token aleatorio>
Referer: https://www.pinterest.com/
```

Detalles de robustez:

- `resolve` reintenta una vez tras un 403/429, refrescando `csrftoken` y `X-APP-VERSION`.
- Si un recurso falla, se descarga el HTML del pin/tablero y se busca el estado en:
  - `<script id="__PWS_INITIAL_PROPS__">` → `initialReduxState` (formato 2025-2026),
  - `<script id="__PWS_DATA__">` (formato anterior),
  - `window.__PWS_RELAY_REGISTER_COMPLETED_REQUEST__("urlencoded-json", {...})`.
- La paginación de `BoardFeed` usa `resource.options.bookmarks`; se detiene con
  `-end-`, prefijos `Y2JOb25lO` o bookmarks vacíos. Hay pausas de ~350-600 ms entre páginas.
- Imágenes: se prefiere `images.orig.url`; si no existe, la mayor resolución disponible.
- Videos: Pinterest suele exponer solo HLS (`V_HLSV4` / `.m3u8`), por eso yt-dlp es
  obligatorio para pines de video y stories con video.

## YouTube (video y audio)

1. `YoutubeScreen` acepta watch, Shorts, live terminado, youtu.be, embed, music y un id
   suelto de 11 caracteres; `YouTubeApi.normalize` lo reduce a `watch?v=<id>` (descarta
   listas y parámetros).
2. `youtubePreview` ejecuta `yt-dlp -J --no-playlist` y `YouTubeApi.parse` construye dos
   listas dinámicas:
   - **Video**: agrupa por lado corto `min(width, height)` para que los Shorts verticales
     se etiqueten por su lado corto (1080p, 1440p, 2160p…). Se descartan storyboards
     (`mhtml`, lado < 144) y los formatos HLS/m3u8 (duplican los DASH y suelen dar 403);
     se prefiere MP4 + H.264 y luego AV1. Se guarda el `format_id` exacto.
   - **Audio**: todos los formatos solo-audio (sin duplicados `-drc` ni m3u8), con su
     códec y kbps; además la UI añade presets MP3 320/256/192/128/96.
3. La UI permite elegir Video o Audio y la calidad exacta antes de descargar.
4. `youtubeDownload` crea un job con `network = "youtube"` y `kind = "video" | "audio"`.
   El job vuelve a resolver el video (para no confiar en la vista previa) y llama a
   `VideoEngine.downloadYouTube`:
   - Video: `-f "<formatId>+ba[ext=m4a]/<formatId>+ba/<formatId>"` y
     `--merge-output-format mp4/mkv`. Preferir M4A evita MKV cuando hay AAC.
   - Audio original: `-f "ba/b" -x --audio-format best` (conserva M4A/Opus).
   - MP3: `-f "ba/b" -x --audio-format mp3 --audio-quality <kbps>K` con FFmpeg.
5. Se guarda en `Movies/Pinvault+` (video, MIME según extensión) o
   `Music/Pinvault+` (audio) vía `MediaStoreSaver`.
6. Los directos en curso se rechazan con un mensaje claro; los errores habituales de
   yt-dlp (bot check, privado, edad, 403…) se traducen en `YouTubeApi.friendlyMessage`.

### Clientes de yt-dlp y bloqueo anti-bot

youtubedl-android no incluye un runtime JS (Deno/QuickJS), así que yt-dlp no puede
generar PO tokens. En la práctica sólo el cliente `visionos` devuelve formatos sin
token; `web`, `android`, `tv_samsung`, `web_embedded`… responden
`Sign in to confirm you're not a bot` o `No video formats found!`.

- `YouTubeApi.clientAttempts(hasSession)` define el orden:
  - **Sin cuenta**: `null` (yt-dlp elige `visionos`) → `ios_producer` → `tv_samsung`
    → `web_embedded` → `mweb` → `android`.
  - **Con cuenta**: `web` (las cookies evitan el bot check) → `tv_samsung` →
    `web_embedded` → `null` → `ios_producer`.
- `isRetryable` / `isFatal` deciden si merece la pena probar otro cliente (403, DRM,
  “No video formats found”, 429, timeout) o si el vídeo es privado, de miembros, tiene
  restricción de edad, etc.
- La vista previa devuelve el cliente que resolvió los formatos; la descarga lo
  reintenta primero para que los `format_id` sigan siendo válidos y, si ese cliente
  falla, cae a la calidad automática antes de cambiar de cliente.

### Sesión de YouTube (WebView + cookies)

- `YouTubeLoginActivity` abre `m.youtube.com` en un `WebView` con user-agent de Chrome
  (sin `wv`) y un botón **Vista escritorio** por si Google rechaza el login móvil.
- **Listo** lee `CookieManager.getCookie()` para `.youtube.com` y `.google.com`, descarta
  `__Host-*` y guarda `filesDir/cookies/youtube.txt` en formato Netscape vía
  `CookieStore` (también `savedAt`, `loggedIn` y nº de cookies en `SharedPreferences`).
- Se considera sesión iniciada si aparece `LOGIN_INFO`, `SID`, `SAPISID`,
  `__Secure-1PSID` o `__Secure-3PSID`. **Sólo entonces** se pasa `--cookies` a yt-dlp:
  YouTube deja cookies incluso sin cuenta y usarlas forzaría clientes autenticados.
- La pantalla de YouTube y **Ajustes** muestran el estado (cuenta conectada / cookies sin
  cuenta / sin sesión), permiten renovarla y cerrarla (borra el archivo y las cookies del
  WebView). El cambio llega a Flutter por el evento `{type: "youtubeSession"}`.

### yt-dlp empaquetado y actualización

- El binario viaja en `android/app/src/main/res/raw/ytdlp` (zipapp `2026.12.12`, porque el
  `2024.09.27` de youtubedl-android 0.17.4 ya no resuelve YouTube).
- La librería solo copia el recurso si el binario extraído no existe. `VideoEngine`
  guarda la versión empaquetada en `SharedPreferences (pinvault)` y, si cambia, borra
  `noBackupFilesDir/youtubedl-android/yt-dlp/yt-dlp` para forzar la recopia, respetando
  la versión que el usuario haya actualizado desde Ajustes.
- **Ajustes → Actualizar yt-dlp** llama a `YoutubeDL.updateYoutubeDL(STABLE)` y guarda la
  versión resultante; los eventos `{type: "engine", state: ...}` informan del progreso.

## Cola de descargas

`DownloadManager` mantiene un `ConcurrentHashMap<String, JobRuntime>` y emite snapshots
serializables. Reglas:

- Imágenes: hasta **4 en paralelo** (`Semaphore`).
- Videos: **1 a la vez** (`Mutex`) porque yt-dlp es pesado y usa FFmpeg.
- Cancelar un job cancela su corrutina y destruye el proceso de yt-dlp asociado
  (`destroyProcessById`).
- El estado del job: `queued → resolving → downloading → completed | failed | cancelled`.
- Se conservan los últimos 120 elementos por job para el historial de la UI.

## Guardado

- **Android 10+**: `MediaStore` con `RELATIVE_PATH`, `IS_PENDING` y nombres únicos
  (`nombre_2.ext` si ya existe). No requiere permisos de almacenamiento.
- **Android 9 y anteriores**: carpeta pública + `MediaScannerConnection` y permiso
  `WRITE_EXTERNAL_STORAGE` solicitado desde `MainActivity`.
- Carpetas: `Pictures/Pinvault+` para imágenes y `Movies/Pinvault+` para videos. En
  tableros y secciones se añade una subcarpeta con el nombre del tablero.
- Los nombres se sanean (sin `\/:*?"<>|`), se recortan a 48 caracteres y llevan el id del
  pin para evitar colisiones.

## Contrato Flutter ↔ Kotlin

Método `pinvault/core`:

| Método | Entrada | Salida |
| --- | --- | --- |
| `preview` | `{url, imageQuality}` | mapa de `ResolvedTarget` |
| `download` | `{url, folder, maxItems, includeVideos, imageQuality}` | `jobId` |
| `cancel` | `{jobId}` | `true` |
| `cancelAll` | — | `true` |
| `consumeSharedText` | — | texto compartido o `null` |
| `openGallery` | — | `bool` |
| `getSettings` / `saveSettings` | mapa | mapa / `bool` |
| `engineStatus` | — | `{ready, error}` |

Eventos `pinvault/events`:

```jsonc
{"type": "job",    "job": { "id": "...", "status": "downloading", "progress": 0.42, ... }}
{"type": "toast",  "message": "Descarga terminada: 12 archivos"}
{"type": "shared", "text": "https://www.pinterest.com/pin/..."}
```

Los eventos se encolan si Flutter aún no está escuchando (máximo 40) y se entregan en el
hilo principal.

## UI

- Tema propio (oscuro/claro/sistema) con `material_ui`, gradientes por red y tarjetas
  redondeadas; sin dependencias de UI externas.
- `AppScope` (InheritedNotifier) expone `AppState`; las pantallas se reconstruyen al
  cambiar el estado.
- `IndexedStack` conserva el scroll y el texto del analizador al cambiar de pestaña.
- La vista previa completa se abre como ruta propia (`PreviewPage`) para aprovechar toda
  la pantalla y el gesto de volver.
- Enlaces compartidos desde otras apps entran por `ACTION_SEND` (`text/plain`) y se
  consumen al abrir Pinterest.

## Siguientes fases

1. **TikTok / X / YouTube**: reutilizan `VideoEngine` (yt-dlp ya soporta las tres).
   Falta un extractor de metadatos por red y su ventana dedicada (la tarjeta ya existe en
   `NetworksScreen`).
2. **WebView + cookies**: YouTube ya lo usa (ver arriba); falta aplicarlo a TikTok/X y
   cifrar `cookies.txt` con Android Keystore.
3. **Servicio en primer plano**: mantener la cola viva con notificación de progreso y
   supervivencia al cerrar la app (`ForegroundService` + `DownloadManager` como singleton).
4. **Burbuja flotante**: `SYSTEM_ALERT_WINDOW` + `Service` para pegar enlaces sobre
   Pinterest/TikTok sin salir de la app de origen.
5. **Lote y relacionados**: selección múltiple de miniaturas, `RelatedPinFeed` ya
   implementado en la API para “imágenes relacionadas”.
