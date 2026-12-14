String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final decimals = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}

String formatClock(int millis) {
  if (millis <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = DateTime.now();
  final sameDay = date.year == now.year &&
      date.month == now.month &&
      date.day == now.day;
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  if (sameDay) return '$hh:$mm';
  final dd = date.day.toString().padLeft(2, '0');
  final mo = date.month.toString().padLeft(2, '0');
  return '$dd/$mo $hh:$mm';
}

String formatDuration(int seconds) {
  if (seconds <= 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '$m:${s.toString().padLeft(2, '0')}';
}

String detectNetwork(String? input) {
  final value = (input ?? '').toLowerCase().trim();
  if (value.isEmpty) return 'unknown';
  if (value.contains('pinterest.') || value.contains('pin.it')) {
    return 'pinterest';
  }
  if (value.contains('tiktok.')) return 'tiktok';
  if (value.contains('twitter.') || value.contains('x.com')) return 'x';
  if (value.contains('youtube.') || value.contains('youtu.be')) {
    return 'youtube';
  }
  if (value.contains('facebook.') || value.contains('fb.watch')) {
    return 'facebook';
  }
  if (value.contains('instagram.')) return 'instagram';
  if (RegExp(r'^\d{5,30}$').hasMatch(value)) return 'pinterest';
  return 'unknown';
}

String networkLabel(String network) {
  switch (network) {
    case 'pinterest':
      return 'Pinterest';
    case 'tiktok':
      return 'TikTok';
    case 'x':
      return 'X / Twitter';
    case 'youtube':
      return 'YouTube';
    case 'facebook':
      return 'Facebook';
    case 'instagram':
      return 'Instagram';
    default:
      return 'Enlace';
  }
}

String kindLabel(String kind) {
  switch (kind) {
    case 'board':
      return 'Tablero';
    case 'section':
      return 'Sección';
    case 'pin':
      return 'Pin';
    case 'video':
      return 'Video';
    case 'audio':
      return 'Audio';
    default:
      return 'Contenido';
  }
}

String qualityLabel(String quality) {
  switch (quality) {
    case '736':
      return '736 px';
    case '474':
      return '474 px';
    default:
      return 'Original';
  }
}

String extractUrl(String text) {
  final match = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false)
      .firstMatch(text);
  if (match != null) {
    return match.group(0)!.replaceAll(RegExp(r'[.,;)\]}]+$'), '');
  }
  final raw = text.trim();
  if (RegExp(r'^\d{5,30}$').hasMatch(raw)) return raw;
  if (raw.contains('pinterest.') || raw.contains('pin.it')) return raw;
  return raw;
}
