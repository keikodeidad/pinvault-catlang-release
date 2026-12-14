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
  }) async {
    final result = await _methods.invokeMethod<String>('download', {
      'url': url,
      'folder': settings.folder,
      'maxItems': settings.maxItems,
      'includeVideos': settings.includeVideos,
      'imageQuality': settings.imageQuality,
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
