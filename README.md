# Pinvault+

Descarga pines, imágenes, GIFs y videos de Pinterest en su mejor calidad. Interfaz Flutter,
motor nativo en Kotlin y cola de descargas con yt-dlp para video HLS.

> Estado: **MVP de Pinterest funcional**. TikTok, X/Twitter y YouTube tienen su ventana
> preparada y el motor listo, pero sus extractores llegan en la siguiente fase.

## Qué hace hoy

- Pines individuales, tableros completos y secciones.
- Imágenes originales (`images.orig`), carruseles, stories y GIFs.
- Videos HLS con yt-dlp + FFmpeg.
- Enlaces cortos `pin.it` y enlaces compartidos desde otras apps (`ACTION_SEND`).
- Cola con progreso, cancelación individual o total e historial de la sesión.
- Guardado en `Pictures/Pinvault+` y `Movies/Pinvault+`, con subcarpeta por tablero.
- Calidad configurable (original, 736 px, 474 px), límite de elementos y tema
  oscuro/claro/sistema.

## Requisitos

- Flutter 3.47+ (probado con 3.50.1 / Dart 3.14).
- Android SDK 36, JDK 17.
- Dispositivo o emulador Android 7+ (probado en API 37).

## Compilar

```bash
flutter pub get
flutter build apk --debug
flutter install            # o adb install build/app/outputs/flutter-apk/app-debug.apk
```

La primera descarga de video tarda más: yt-dlp/FFmpeg se extraen de los `.so` empaquetados
(`useLegacyPackaging = true`).

## Estructura

```
lib/
  main.dart               app, tema y navegación inferior
  core/                   estado, modelos, canal nativo, formato y tema
  screens/                Pinterest, Redes, Descargas, Ajustes, vista previa
  widgets/                analizador, tarjeta de vista previa, job, comunes
android/app/src/main/kotlin/com/pinvault/pinvault_plus/
  MainActivity.kt         FlutterActivity, permisos y enlaces compartidos
  PinvaultBridge.kt       MethodChannel + EventChannel
  core/                   API de Pinterest, HTML, descargas, MediaStore, yt-dlp
docs/ARCHITECTURE.md      diseño, contrato de canales y siguientes fases
```

## Aviso

Pinvault+ solo descarga contenido público. Guarda únicamente material que tengas permiso
de usar y respeta los términos de cada plataforma y los derechos de sus autores.
