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

  double get progress {
    if (total > 0) {
      return (completed / total).clamp(0.0, 1.0);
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
