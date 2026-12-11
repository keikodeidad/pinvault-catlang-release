# Pinvault+ — Arquitectura

Pinvault+ es una app Android para guardar contenido público de Pinterest (y, más adelante,
TikTok, X/Twitter y YouTube). La interfaz está hecha en **Flutter** y toda la lógica de red,
extracción y guardado vive en **Kotlin**, expuesta a Flutter con canales de plataforma.

```
┌──────────────────────────── Flutter (lib/) ────────────────────────────┐
│  main.dart → AppShell (NavigationBar + IndexedStack)                   │
│    ├─ PinterestScreen   analizador + vista previa + actividad          │
│    ├─ NetworksScreen    ventanas por red (Pinterest activa)            │
│    ├─ DownloadsScreen   cola, progreso, historial                      │
│    └─ SettingsScreen    carpeta, calidad, videos, tema                 │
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
│  DownloadManager     cola, concurrencia, progreso, cancelación         │
│  MediaStoreSaver     guardado scoped (Q+) y legado (<Q)                │
│  VideoEngine         yt-dlp + FFmpeg para HLS y redes futuras          │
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
2. **WebView + cookies**: para contenido que requiere sesión. Las cookies se inyectarían
   en `OkHttp` y en yt-dlp (`--cookies`), guardadas cifradas con Android Keystore.
3. **Servicio en primer plano**: mantener la cola viva con notificación de progreso y
   supervivencia al cerrar la app (`ForegroundService` + `DownloadManager` como singleton).
4. **Burbuja flotante**: `SYSTEM_ALERT_WINDOW` + `Service` para pegar enlaces sobre
   Pinterest/TikTok sin salir de la app de origen.
5. **Lote y relacionados**: selección múltiple de miniaturas, `RelatedPinFeed` ya
   implementado en la API para “imágenes relacionadas”.
