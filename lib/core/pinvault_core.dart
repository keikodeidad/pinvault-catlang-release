import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

class PinvaultCore {
  static const _methods = MethodChannel('pinvault/core');
  static const _events = EventChannel('pinvault/events');

  Stream<Map<String, dynamic>> get events => _events
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map((event) => _map(event))
      .handleError((Object error) {
        // Si el lado nativo todavía no está listo, Flutter reintenta al abrir
        // la pantalla de descargas. No queremos romper la app por un evento.
      });

  Future<PreviewModel> preview(String url, {String imageQuality = 'orig'}) async {
    final result = await _methods.invokeMethod<dynamic>('preview', {
      'url': url,
      'imageQuality': imageQuality,
    });
    return PreviewModel.fromMap(_map(result));
  }

  Future<String> download({
    required String url,
    required SettingsModel settings,
    List<String>? selectedIds,
  }) async {
    final result = await _methods.invokeMethod<String>('download', {
      'url': url,
      'folder': settings.folder,
      'maxItems': settings.maxItems,
      'includeVideos': settings.includeVideos,
      'imageQuality': settings.imageQuality,
      if (selectedIds != null && selectedIds.isNotEmpty) 'pinIds': selectedIds,
    });
    if (result == null || result.isEmpty) {
      throw const PinvaultCoreException('No se pudo crear la descarga.');
    }
    return result;
  }

  /// Descarga una lista explícita de pins de Pinterest (p. ej. relacionados).
  Future<String> downloadSelection({
    required List<String> pinIds,
    required SettingsModel settings,
    String? title,
  }) async {
    final result = await _methods.invokeMethod<String>('downloadSelection', {
      'pinIds': pinIds,
      'folder': settings.folder,
      'maxItems': settings.maxItems,
      'includeVideos': settings.includeVideos,
      'imageQuality': settings.imageQuality,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    });
    if (result == null || result.isEmpty) {
      throw const PinvaultCoreException('No se pudo crear la descarga.');
    }
    return result;
  }

  Future<YouTubeVideoModel> youtubePreview(String url) async {
    final result = await _methods.invokeMethod<dynamic>('youtubePreview', {
      'url': url,
    });
    return YouTubeVideoModel.fromMap(_map(result));
  }

  Future<String> youtubeDownload({
    required String url,
    required String mode,
    required SettingsModel settings,
    int height = 0,
    String? formatId,
    String? audioFormatId,
    int mp3Bitrate = 0,
    String? client,
  }) async {
    final result = await _methods.invokeMethod<String>('youtubeDownload', {
      'url': url,
      'folder': settings.folder,
      'mode': mode,
      'height': height,
      'formatId': formatId,
      'audioFormatId': audioFormatId,
      'mp3Bitrate': mp3Bitrate,
      'client': client,
    });
    if (result == null || result.isEmpty) {
      throw const PinvaultCoreException('No se pudo crear la descarga.');
    }
    return result;
  }

  Future<YouTubeVideoModel> tiktokPreview(String url) async {
    final result = await _methods.invokeMethod<dynamic>('tiktokPreview', {
      'url': url,
    });
    return YouTubeVideoModel.fromMap(_map(result));
  }

  Future<String> tiktokDownload({
    required String url,
    required String mode,
    required SettingsModel settings,
    int height = 0,
    String? formatId,
    String? audioFormatId,
    int mp3Bitrate = 0,
  }) async {
    final result = await _methods.invokeMethod<String>('tiktokDownload', {
      'url': url,
      'folder': settings.folder,
      'mode': mode,
      'height': height,
      'formatId': formatId,
      'audioFormatId': audioFormatId,
      'mp3Bitrate': mp3Bitrate,
    });
    if (result == null || result.isEmpty) {
      throw const PinvaultCoreException('No se pudo crear la descarga.');
    }
    return result;
  }

  Future<void> cancel(String jobId) async {
    await _methods.invokeMethod<bool>('cancel', {'jobId': jobId});
  }

  Future<void> cancelAll() async {
    await _methods.invokeMethod<bool>('cancelAll');
  }

  Future<String?> consumeSharedText() async {
    return _methods.invokeMethod<String>('consumeSharedText');
  }

  Future<bool> openGallery() async {
    return await _methods.invokeMethod<bool>('openGallery') ?? false;
  }

  Future<SettingsModel> loadSettings() async {
    final result = await _methods.invokeMethod<dynamic>('getSettings');
    return SettingsModel.fromMap(_map(result));
  }

  Future<void> saveSettings(SettingsModel settings) async {
    await _methods.invokeMethod<bool>('saveSettings', settings.toMap());
  }

  Future<Map<String, dynamic>> engineStatus() async {
    final result = await _methods.invokeMethod<dynamic>('engineStatus');
    return _map(result);
  }

  Future<void> initEngine() async {
    try {
      await _methods.invokeMethod<void>('initEngine');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> updateEngine() async {
    final result = await _methods.invokeMethod<dynamic>('updateEngine');
    return _map(result);
  }

  Future<YouTubeSessionModel> youtubeSession() async {
    final result = await _methods.invokeMethod<dynamic>('youtubeSession');
    return YouTubeSessionModel.fromMap(_map(result));
  }

  /// Abre el navegador de login y devuelve el estado al cerrarse.
  Future<YouTubeSessionModel> connectYouTube() async {
    final result = await _methods.invokeMethod<dynamic>('connectYouTube');
    return YouTubeSessionModel.fromMap(_map(result));
  }

  Future<YouTubeSessionModel> clearYouTubeSession() async {
    final result = await _methods.invokeMethod<dynamic>('clearYouTubeSession');
    return YouTubeSessionModel.fromMap(_map(result));
  }

  /// Abre la vista previa de un pin por su ID (incluye relacionados cacheados).
  Future<PreviewModel> pinPreview(String pinId) async {
    final result = await _methods.invokeMethod<dynamic>('pinPreview', {
      'pinId': pinId,
    });
    return PreviewModel.fromMap(_map(result));
  }

  /// Obtiene pines relacionados para un pin dado (Pinterest)
  Future<List<PreviewItemModel>> relatedPins(String pinId, {int limit = 20}) async {
    final result = await _methods.invokeMethod<dynamic>('relatedPins', {
      'pinId': pinId,
      'limit': limit,
    });
    if (result is List) {
      return result
          .whereType<Map>()
          .map((e) => PreviewItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    }
    return const [];
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(
        jsonDecode(jsonEncode(value)) as Map,
      );
    }
    return <String, dynamic>{};
  }
}

class PinvaultCoreException implements Exception {
  const PinvaultCoreException(this.message);
  final String message;

  @override
  String toString() => message;
}

String readableError(Object error) {
  if (error is PlatformException) {
    return error.message ?? 'Ocurrió un error inesperado.';
  }
  if (error is PinvaultCoreException) {
    return error.message;
  }
  return error.toString().replaceFirst('Exception: ', '');
}
