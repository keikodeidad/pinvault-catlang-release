import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'pinvault_core.dart';

class AppState extends ChangeNotifier {
  AppState({PinvaultCore? core}) : core = core ?? PinvaultCore();

  final PinvaultCore core;

  SettingsModel settings = SettingsModel.defaults;
  final Map<String, JobModel> jobs = {};
  PreviewModel? preview;
  bool analyzing = false;
  bool initialized = false;
  String? error;
  String? pendingUrl;
  String? notice;
  String engineState = 'idle';
  String? engineMessage;
  String? engineVersion;
  String? engineBundledVersion;
  YouTubeSessionModel youtubeSession = YouTubeSessionModel.empty;
  bool connectingSession = false;
  int tabIndex = 0;

  StreamSubscription<Map<String, dynamic>>? _subscription;
  int _noticeId = 0;

  Future<void> init() async {
    if (initialized) return;
    initialized = true;
    _subscription = core.events.listen(_onEvent, onError: (_) {});
    try {
      settings = await core.loadSettings();
    } catch (_) {
      settings = SettingsModel.defaults;
    }
    // Inicializar el motor yt-dlp en segundo plano al arrancar la app
    unawaited(core.initEngine().then((_) => refreshEngineStatus()));
    unawaited(refreshYouTubeSession());
    try {
      final shared = await core.consumeSharedText();
      if (shared != null && shared.trim().isNotEmpty) {
        pendingUrl = shared.trim();
      }
    } catch (_) {
      // Sin enlace compartido.
    }
    notifyListeners();
  }

  List<JobModel> get activeJobs {
    final list = jobs.values.where((job) => job.isActive).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  List<JobModel> get finishedJobs {
    final list = jobs.values.where((job) => !job.isActive).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  int get completedFiles =>
      jobs.values.fold<int>(0, (sum, job) => sum + job.completed);

  int get failedFiles =>
      jobs.values.fold<int>(0, (sum, job) => sum + job.failed);

  int get noticeId => _noticeId;

  Future<PreviewModel?> analyze(String url) async {
    analyzing = true;
    error = null;
    preview = null;
    notifyListeners();
    try {
      preview = await core.preview(url, imageQuality: settings.imageQuality);
      return preview;
    } catch (e) {
      error = readableError(e);
      return null;
    } finally {
      analyzing = false;
      notifyListeners();
    }
  }

  Future<String?> startDownload({PreviewModel? target, List<PreviewItemModel>? selectedItems}) async {
    final item = target ?? preview;
    if (item == null) return null;
    error = null;
    notifyListeners();
    try {
      final selectedIds = selectedItems != null && selectedItems.isNotEmpty
          ? selectedItems.map((e) => e.id).where((id) => id.isNotEmpty).toList()
          : null;
      final id = await core.download(
        url: item.url,
        settings: settings,
        selectedIds: selectedIds,
      );
      tabIndex = 2;
      notice = selectedIds != null && selectedIds.length > 1
          ? '${selectedIds.length} pines añadidos a la cola'
          : 'Descarga añadida a la cola';
      _noticeId++;
      notifyListeners();
      return id;
    } catch (e) {
      error = readableError(e);
      notifyListeners();
      return null;
    }
  }

  /// Descarga una selección explícita de pins (p. ej. pines relacionados).
  Future<String?> startPinSelection({
    required List<String> pinIds,
    String? title,
  }) async {
    final ids = pinIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (ids.isEmpty) return null;
    error = null;
    notifyListeners();
    try {
      final id = await core.downloadSelection(
        pinIds: ids,
        settings: settings,
        title: title,
      );
      tabIndex = 2;
      notice = ids.length == 1
          ? 'Pin añadido a la cola'
          : '${ids.length} pines añadidos a la cola';
      _noticeId++;
      notifyListeners();
      return id;
    } catch (e) {
      error = readableError(e);
      notifyListeners();
      return null;
    }
  }

  /// Obtiene pines relacionados para un pin (Pinterest)
  Future<List<PreviewItemModel>> fetchRelatedPins(String pinId, {int limit = 20}) =>
      core.relatedPins(pinId, limit: limit);

  /// Abre un pin relacionado usando el objeto ya descargado (o lo resuelve).
  Future<PreviewModel?> openPinPreview(String pinId) async {
    error = null;
    try {
      return await core.pinPreview(pinId);
    } catch (e) {
      error = readableError(e);
      notifyListeners();
      return null;
    }
  }

  Future<YouTubeVideoModel> resolveYouTube(String url) =>
      core.youtubePreview(url);

  Future<YouTubeVideoModel> resolveTikTok(String url) =>
      core.tiktokPreview(url);

  Future<String?> startYouTubeDownload({
    required String url,
    required String mode,
    String? formatId,
    String? audioFormatId,
    int height = 0,
    int mp3Bitrate = 0,
    String? client,
  }) async {
    error = null;
    notifyListeners();
    try {
      final id = await core.youtubeDownload(
        url: url,
        mode: mode,
        settings: settings,
        height: height,
        formatId: formatId,
        audioFormatId: audioFormatId,
        mp3Bitrate: mp3Bitrate,
        client: client,
      );
      notice = mode == 'audio'
          ? 'Audio añadido a la cola'
          : 'Video añadido a la cola';
      _noticeId++;
      notifyListeners();
      return id;
    } catch (e) {
      error = readableError(e);
      notifyListeners();
      return null;
    }
  }

  Future<String?> startTikTokDownload({
    required String url,
    required String mode,
    String? formatId,
    String? audioFormatId,
    int height = 0,
    int mp3Bitrate = 0,
  }) async {
    error = null;
    notifyListeners();
    try {
      final id = await core.tiktokDownload(
        url: url,
        mode: mode,
        settings: settings,
        height: height,
        formatId: formatId,
        audioFormatId: audioFormatId,
        mp3Bitrate: mp3Bitrate,
      );
      notice = mode == 'audio'
          ? 'Audio añadido a la cola'
          : 'Video añadido a la cola';
      _noticeId++;
      notifyListeners();
      return id;
    } catch (e) {
      error = readableError(e);
      notifyListeners();
      return null;
    }
  }

  Future<void> cancelJob(String jobId) async {
    await core.cancel(jobId);
  }

  Future<void> cancelAll() async {
    await core.cancelAll();
  }

  Future<void> updateSettings(SettingsModel value) async {
    settings = value;
    notifyListeners();
    try {
      await core.saveSettings(value);
    } catch (e) {
      error = readableError(e);
      notifyListeners();
    }
  }

  Future<void> refreshEngineStatus() async {
    try {
      final status = await core.engineStatus();
      engineState = status['ready'] == true ? 'ready' : 'idle';
      engineMessage = status['error'] as String?;
      engineVersion = status['version'] as String?;
      engineBundledVersion = status['bundledVersion'] as String?;
      notifyListeners();
    } catch (_) {
      // El motor se inicia al primer video.
    }
  }

  Future<void> initEngine() async {
    try {
      await core.initEngine();
    } catch (_) {
      // El detalle queda en engineMessage vía engineStatus.
    }
    await refreshEngineStatus();
  }

  Future<bool> updateEngine() async {
    engineState = 'updating';
    engineMessage = 'Buscando la última versión de yt-dlp…';
    notifyListeners();
    try {
      final result = await core.updateEngine();
      engineVersion = result['version'] as String? ?? engineVersion;
      engineState = 'ready';
      engineMessage = null;
      notice = 'yt-dlp actualizado${engineVersion != null ? ': $engineVersion' : ''}';
      _noticeId++;
      notifyListeners();
      return true;
    } catch (e) {
      engineState = 'idle';
      engineMessage = readableError(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshYouTubeSession() async {
    try {
      youtubeSession = await core.youtubeSession();
      notifyListeners();
    } catch (_) {
      // El canal aún no está listo (por ejemplo en pruebas de widgets).
    }
  }

  /// Abre el navegador integrado para iniciar sesión en YouTube.
  Future<YouTubeSessionModel?> connectYouTube() async {
    if (connectingSession) return null;
    connectingSession = true;
    notifyListeners();
    try {
      youtubeSession = await core.connectYouTube();
      notice = youtubeSession.loggedIn
          ? 'Sesión de YouTube conectada'
          : 'Cookies de YouTube guardadas';
      _noticeId++;
      notifyListeners();
      return youtubeSession;
    } catch (e) {
      error = readableError(e);
      notice = error;
      _noticeId++;
      notifyListeners();
      return null;
    } finally {
      connectingSession = false;
      notifyListeners();
    }
  }

  Future<void> clearYouTubeSession() async {
    try {
      youtubeSession = await core.clearYouTubeSession();
      notice = 'Sesión de YouTube cerrada';
      _noticeId++;
      notifyListeners();
    } catch (e) {
      error = readableError(e);
      notifyListeners();
    }
  }

  Future<bool> openGallery() async {
    try {
      return await core.openGallery();
    } catch (_) {
      return false;
    }
  }

  void setTab(int index) {
    if (tabIndex == index) return;
    tabIndex = index;
    notifyListeners();
  }

  String? takePendingUrl() {
    final value = pendingUrl;
    pendingUrl = null;
    return value;
  }

  void clearNotice() {
    notice = null;
  }

  void clearFinished() {
    jobs.removeWhere((_, job) => job.isDone);
    notifyListeners();
  }

  void _onEvent(Map<String, dynamic> event) {
    final type = event['type'];
    if (type == 'job') {
      final raw = event['job'];
      if (raw is Map) {
        final job = JobModel.fromMap(Map<String, dynamic>.from(raw));
        final previous = jobs[job.id];
        jobs[job.id] = job;
        if (job.isDone && previous?.status != job.status) {
          if (job.status == 'completed') {
            notice = 'Listo: ${job.completed} archivos guardados';
          } else if (job.status == 'failed') {
            notice = job.error ?? 'La descarga falló';
          }
          _noticeId++;
        }
        notifyListeners();
      }
    } else if (type == 'toast') {
      notice = event['message'] as String?;
      _noticeId++;
      notifyListeners();
    } else if (type == 'shared') {
      final text = event['text'] as String?;
      if (text != null && text.trim().isNotEmpty) {
        pendingUrl = text.trim();
        tabIndex = 0;
        notice = 'Enlace recibido. Toca Analizar.';
        _noticeId++;
        notifyListeners();
      }
    } else if (type == 'engine') {
      engineState = '${event['state'] ?? 'idle'}';
      engineMessage = event['message'] as String?;
      notifyListeners();
    } else if (type == 'youtubeSession') {
      final raw = event['session'];
      if (raw is Map) {
        youtubeSession = YouTubeSessionModel.fromMap(
          Map<String, dynamic>.from(raw),
        );
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
