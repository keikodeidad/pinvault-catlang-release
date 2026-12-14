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

  Future<String?> startDownload({PreviewModel? target}) async {
    final item = target ?? preview;
    if (item == null) return null;
    error = null;
    notifyListeners();
    try {
      final id = await core.download(url: item.url, settings: settings);
      tabIndex = 2;
      notice = 'Descarga añadida a la cola';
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
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
