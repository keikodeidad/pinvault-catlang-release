class PreviewItemModel {
  const PreviewItemModel({
    required this.id,
    required this.title,
    required this.thumbnail,
    required this.type,
    required this.mediaCount,
    required this.author,
    required this.board,
  });

  final String id;
  final String title;
  final String? thumbnail;
  final String type;
  final int mediaCount;
  final String? author;
  final String? board;

  bool get isVideo => type == 'video';

  factory PreviewItemModel.fromMap(Map<String, dynamic> map) {
    return PreviewItemModel(
      id: '${map['id'] ?? ''}',
      title: '${map['title'] ?? 'Pin sin título'}',
      thumbnail: map['thumbnail'] as String?,
      type: '${map['type'] ?? 'image'}',
      mediaCount: (map['mediaCount'] as num?)?.toInt() ?? 1,
      author: map['author'] as String?,
      board: map['board'] as String?,
    );
  }
}

class PreviewModel {
  const PreviewModel({
    required this.network,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.total,
    required this.items,
    required this.url,
    required this.boardName,
  });

  final String network;
  final String kind;
  final String title;
  final String? subtitle;
  final String? cover;
  final int total;
  final List<PreviewItemModel> items;
  final String url;
  final String? boardName;

  bool get isBoard => kind == 'board' || kind == 'section';

  int get mediaCount =>
      items.fold<int>(0, (sum, item) => sum + item.mediaCount);

  int get itemCount => items.length;

  factory PreviewModel.fromMap(Map<String, dynamic> map) {
    final rawItems = (map['items'] as List?) ?? const [];
    return PreviewModel(
      network: '${map['network'] ?? 'pinterest'}',
      kind: '${map['kind'] ?? 'pin'}',
      title: '${map['title'] ?? 'Pinterest'}',
      subtitle: map['subtitle'] as String?,
      cover: map['cover'] as String?,
      total: (map['total'] as num?)?.toInt() ?? rawItems.length,
      items: rawItems
          .whereType<Map>()
          .map((e) => PreviewItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      url: '${map['url'] ?? ''}',
      boardName: map['boardName'] as String?,
    );
  }
}

class JobItemModel {
  const JobItemModel({
    required this.title,
    required this.type,
    required this.status,
    required this.file,
    required this.path,
    required this.error,
  });

  final String title;
  final String type;
  final String status;
  final String? file;
  final String? path;
  final String? error;

  factory JobItemModel.fromMap(Map<String, dynamic> map) {
    return JobItemModel(
      title: '${map['title'] ?? 'Archivo'}',
      type: '${map['type'] ?? 'image'}',
      status: '${map['status'] ?? 'ok'}',
      file: map['file'] as String?,
      path: map['path'] as String?,
      error: map['error'] as String?,
    );
  }
}

class JobModel {
  const JobModel({
    required this.id,
    required this.url,
    required this.network,
    required this.kind,
    required this.title,
    required this.status,
    required this.total,
    required this.completed,
    required this.failed,
    required this.bytes,
    required this.current,
    required this.currentProgress,
    required this.error,
    required this.createdAt,
    required this.finishedAt,
    required this.folder,
    required this.items,
  });

  final String id;
  final String url;
  final String network;
  final String kind;
  final String title;
  final String status;
  final int total;
  final int completed;
  final int failed;
  final int bytes;
  final String? current;
  final double currentProgress;
  final String? error;
  final int createdAt;
  final int? finishedAt;
  final String? folder;
  final List<JobItemModel> items;

  bool get isActive =>
      status == 'queued' || status == 'resolving' || status == 'downloading';

  bool get isDone => !isActive;

  bool get isBoard => kind == 'board' || kind == 'section';

  bool get isYouTube => network == 'youtube';

  bool get isTikTok => network == 'tiktok';

  bool get isAudio => kind == 'audio';

  double get progress {
    if (total > 0) {
      final inItem = currentProgress.clamp(0.0, 1.0);
      return ((completed + inItem) / total).clamp(0.0, 1.0);
    }
    return currentProgress.clamp(0.0, 1.0);
  }

  String get statusLabel {
    switch (status) {
      case 'queued':
        return 'En cola';
      case 'resolving':
        return 'Analizando';
      case 'downloading':
        return 'Descargando';
      case 'completed':
        return 'Completado';
      case 'cancelled':
        return 'Cancelado';
      case 'failed':
        return 'Con errores';
      default:
        return status;
    }
  }

  factory JobModel.fromMap(Map<String, dynamic> map) {
    final rawItems = (map['items'] as List?) ?? const [];
    return JobModel(
      id: '${map['id'] ?? ''}',
      url: '${map['url'] ?? ''}',
      network: '${map['network'] ?? 'pinterest'}',
      kind: '${map['kind'] ?? ''}',
      title: '${map['title'] ?? 'Descarga'}',
      status: '${map['status'] ?? 'queued'}',
      total: (map['total'] as num?)?.toInt() ?? 0,
      completed: (map['completed'] as num?)?.toInt() ?? 0,
      failed: (map['failed'] as num?)?.toInt() ?? 0,
      bytes: (map['bytes'] as num?)?.toInt() ?? 0,
      current: map['current'] as String?,
      currentProgress: (map['currentProgress'] as num?)?.toDouble() ?? 0,
      error: map['error'] as String?,
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      finishedAt: (map['finishedAt'] as num?)?.toInt(),
      folder: map['folder'] as String?,
      items: rawItems
          .whereType<Map>()
          .map((e) => JobItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false),
    );
  }
}

class YouTubeQualityModel {
  const YouTubeQualityModel({
    required this.height,
    required this.width,
    required this.videoHeight,
    required this.fps,
    required this.ext,
    required this.codec,
    required this.dynamicRange,
    required this.bytes,
    required this.formatId,
    required this.muxed,
  });

  final int height;
  final int width;
  final int videoHeight;
  final double fps;
  final String ext;
  final String codec;
  final String? dynamicRange;
  final int bytes;
  final String formatId;
  final bool muxed;

  String get tag {
    if (height >= 2160) return '4K';
    if (height >= 1440) return '2K';
    return '${height}p';
  }

  String get label {
    final buffer = StringBuffer(tag);
    if (fps >= 48) buffer.write(' · ${fps.round()} fps');
    if (dynamicRange != null && dynamicRange!.isNotEmpty) {
      buffer.write(' · $dynamicRange');
    }
    return buffer.toString();
  }

  factory YouTubeQualityModel.fromMap(Map<String, dynamic> map) {
    return YouTubeQualityModel(
      height: (map['height'] as num?)?.toInt() ?? 0,
      width: (map['width'] as num?)?.toInt() ?? 0,
      videoHeight: (map['videoHeight'] as num?)?.toInt() ?? 0,
      fps: (map['fps'] as num?)?.toDouble() ?? 0,
      ext: '${map['ext'] ?? ''}',
      codec: '${map['codec'] ?? ''}',
      dynamicRange: map['dynamicRange'] as String?,
      bytes: (map['bytes'] as num?)?.toInt() ?? 0,
      formatId: '${map['formatId'] ?? ''}',
      muxed: map['muxed'] as bool? ?? false,
    );
  }
}

class YouTubeAudioModel {
  const YouTubeAudioModel({
    required this.formatId,
    required this.ext,
    required this.abr,
    required this.codec,
    required this.bytes,
    required this.label,
  });

  final String formatId;
  final String ext;
  final double abr;
  final String codec;
  final int bytes;
  final String label;

  factory YouTubeAudioModel.fromMap(Map<String, dynamic> map) {
    return YouTubeAudioModel(
      formatId: '${map['formatId'] ?? ''}',
      ext: '${map['ext'] ?? ''}',
      abr: (map['abr'] as num?)?.toDouble() ?? 0,
      codec: '${map['codec'] ?? ''}',
      bytes: (map['bytes'] as num?)?.toInt() ?? 0,
      label: '${map['label'] ?? 'Audio'}',
    );
  }
}

class YouTubeVideoModel {
  const YouTubeVideoModel({
    required this.id,
    required this.title,
    required this.author,
    required this.thumbnail,
    required this.duration,
    required this.isLive,
    required this.url,
    required this.videoQualities,
    required this.audioQualities,
    this.client,
  });

  final String id;
  final String title;
  final String? author;
  final String? thumbnail;
  final int duration;
  final bool isLive;
  final String url;
  final List<YouTubeQualityModel> videoQualities;
  final List<YouTubeAudioModel> audioQualities;

  /// Cliente de yt-dlp que resolvió los formatos ("default", "web",
  /// "visionos"...). Se devuelve al descargar para que los format_id
  /// coincidan con la vista previa.
  final String? client;

  factory YouTubeVideoModel.fromMap(Map<String, dynamic> map) {
    final video = (map['videoQualities'] as List?) ?? const [];
    final audio = (map['audioQualities'] as List?) ?? const [];
    return YouTubeVideoModel(
      id: '${map['id'] ?? ''}',
      title: '${map['title'] ?? 'Video de YouTube'}',
      author: map['author'] as String?,
      thumbnail: map['thumbnail'] as String?,
      duration: (map['duration'] as num?)?.toInt() ?? 0,
      isLive: map['isLive'] as bool? ?? false,
      url: '${map['url'] ?? ''}',
      client: map['client'] as String?,
      videoQualities: video
          .whereType<Map>()
          .map((e) => YouTubeQualityModel.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      audioQualities: audio
          .whereType<Map>()
          .map((e) => YouTubeAudioModel.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false),
    );
  }
}

/// Estado de la sesión de YouTube guardada como cookies.txt para yt-dlp.
class YouTubeSessionModel {
  const YouTubeSessionModel({
    required this.hasSession,
    required this.loggedIn,
    required this.count,
    required this.savedAt,
  });

  final bool hasSession;
  final bool loggedIn;
  final int count;
  final int savedAt;

  static const empty = YouTubeSessionModel(
    hasSession: false,
    loggedIn: false,
    count: 0,
    savedAt: 0,
  );

  String get detail {
    if (!hasSession) return 'Sin sesión';
    final cookies = '$count cookies';
    return loggedIn ? 'Cuenta conectada · $cookies' : 'Cookies guardadas · $cookies';
  }

  factory YouTubeSessionModel.fromMap(Map<String, dynamic> map) {
    return YouTubeSessionModel(
      hasSession: map['hasSession'] as bool? ?? false,
      loggedIn: map['loggedIn'] as bool? ?? false,
      count: (map['count'] as num?)?.toInt() ?? 0,
      savedAt: (map['savedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class SettingsModel {
  const SettingsModel({
    required this.folder,
    required this.maxItems,
    required this.includeVideos,
    required this.imageQuality,
    required this.themeMode,
  });

  final String folder;
  final int maxItems;
  final bool includeVideos;
  final String imageQuality;
  final String themeMode;

  static const defaults = SettingsModel(
    folder: 'Pinvault+',
    maxItems: 200,
    includeVideos: true,
    imageQuality: 'orig',
    themeMode: 'dark',
  );

  SettingsModel copyWith({
    String? folder,
    int? maxItems,
    bool? includeVideos,
    String? imageQuality,
    String? themeMode,
  }) {
    return SettingsModel(
      folder: folder ?? this.folder,
      maxItems: maxItems ?? this.maxItems,
      includeVideos: includeVideos ?? this.includeVideos,
      imageQuality: imageQuality ?? this.imageQuality,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  factory SettingsModel.fromMap(Map<String, dynamic> map) {
    return SettingsModel(
      folder: '${map['folder'] ?? 'Pinvault+'}',
      maxItems: (map['maxItems'] as num?)?.toInt() ?? 200,
      includeVideos: map['includeVideos'] as bool? ?? true,
      imageQuality: '${map['imageQuality'] ?? 'orig'}',
      themeMode: '${map['themeMode'] ?? 'dark'}',
    );
  }

  Map<String, dynamic> toMap() => {
        'folder': folder,
        'maxItems': maxItems,
        'includeVideos': includeVideos,
        'imageQuality': imageQuality,
        'themeMode': themeMode,
      };
}
