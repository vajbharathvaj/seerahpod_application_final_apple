import 'dart:convert';

enum OfflineDownloadStatus {
  queued,
  downloading,
  completed,
  failed,
}

extension OfflineDownloadStatusX on OfflineDownloadStatus {
  String get value {
    switch (this) {
      case OfflineDownloadStatus.queued:
        return 'queued';
      case OfflineDownloadStatus.downloading:
        return 'downloading';
      case OfflineDownloadStatus.completed:
        return 'completed';
      case OfflineDownloadStatus.failed:
        return 'failed';
    }
  }

  static OfflineDownloadStatus fromValue(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'downloading':
        return OfflineDownloadStatus.downloading;
      case 'completed':
        return OfflineDownloadStatus.completed;
      case 'failed':
        return OfflineDownloadStatus.failed;
      default:
        return OfflineDownloadStatus.queued;
    }
  }
}

class OfflineDownloadRequest {
  final String trackId;
  final String title;
  final String artist;
  final String audioUrl;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? videoUrl;
  final int? durationSeconds;
  final String? source;

  const OfflineDownloadRequest({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.audioUrl,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.videoUrl,
    this.durationSeconds,
    this.source,
  });
}

class OfflineTrack {
  final String trackId;
  final String title;
  final String artist;
  final String remoteAudioUrl;
  final String? localFilePath;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? videoUrl;
  final int? durationSeconds;
  final String? source;
  final OfflineDownloadStatus status;
  final double downloadProgress;
  final int retryCount;
  final int? fileSizeBytes;
  final String? lastError;
  final int createdAtMs;
  final int updatedAtMs;

  const OfflineTrack({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.remoteAudioUrl,
    required this.localFilePath,
    required this.coverImageUrl,
    required this.coverImageUrls,
    required this.videoUrl,
    required this.durationSeconds,
    required this.source,
    required this.status,
    required this.downloadProgress,
    required this.retryCount,
    required this.fileSizeBytes,
    required this.lastError,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory OfflineTrack.fromMap(Map<String, dynamic> row) {
    final coverImageUrlsJson = (row['cover_image_urls_json'] ?? '[]').toString();
    List<String> coverImageUrls = const [];
    try {
      final decoded = jsonDecode(coverImageUrlsJson);
      if (decoded is List) {
        coverImageUrls = decoded
            .map((entry) => (entry ?? '').toString().trim())
            .where((entry) => entry.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {
      coverImageUrls = const [];
    }

    final progressRaw = row['download_progress'];
    final progress = progressRaw is num
        ? progressRaw.toDouble()
        : double.tryParse((progressRaw ?? '').toString()) ?? 0.0;
    final clampedProgress = progress.clamp(0.0, 1.0);

    return OfflineTrack(
      trackId: (row['track_id'] ?? '').toString().trim(),
      title: (row['title'] ?? '').toString(),
      artist: (row['artist'] ?? '').toString(),
      remoteAudioUrl: (row['remote_audio_url'] ?? '').toString(),
      localFilePath: (row['local_file_path'] ?? '').toString().trim().isEmpty
          ? null
          : (row['local_file_path'] ?? '').toString().trim(),
      coverImageUrl: (row['cover_image_url'] ?? '').toString().trim().isEmpty
          ? null
          : (row['cover_image_url'] ?? '').toString().trim(),
      coverImageUrls: coverImageUrls,
      videoUrl: (row['video_url'] ?? '').toString().trim().isEmpty
          ? null
          : (row['video_url'] ?? '').toString().trim(),
      durationSeconds: row['duration_seconds'] is int
          ? row['duration_seconds'] as int
          : int.tryParse((row['duration_seconds'] ?? '').toString()),
      source: (row['source'] ?? '').toString().trim().isEmpty
          ? null
          : (row['source'] ?? '').toString().trim(),
      status: OfflineDownloadStatusX.fromValue((row['status'] ?? '').toString()),
      downloadProgress: clampedProgress,
      retryCount: row['retry_count'] is int
          ? row['retry_count'] as int
          : int.tryParse((row['retry_count'] ?? '').toString()) ?? 0,
      fileSizeBytes: row['file_size_bytes'] is int
          ? row['file_size_bytes'] as int
          : int.tryParse((row['file_size_bytes'] ?? '').toString()),
      lastError: (row['last_error'] ?? '').toString().trim().isEmpty
          ? null
          : (row['last_error'] ?? '').toString().trim(),
      createdAtMs: row['created_at_ms'] is int
          ? row['created_at_ms'] as int
          : int.tryParse((row['created_at_ms'] ?? '').toString()) ?? 0,
      updatedAtMs: row['updated_at_ms'] is int
          ? row['updated_at_ms'] as int
          : int.tryParse((row['updated_at_ms'] ?? '').toString()) ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'track_id': trackId,
      'title': title,
      'artist': artist,
      'remote_audio_url': remoteAudioUrl,
      'local_file_path': localFilePath,
      'cover_image_url': coverImageUrl,
      'cover_image_urls_json': jsonEncode(coverImageUrls),
      'video_url': videoUrl,
      'duration_seconds': durationSeconds,
      'source': source,
      'status': status.value,
      'download_progress': downloadProgress.clamp(0.0, 1.0),
      'retry_count': retryCount,
      'file_size_bytes': fileSizeBytes,
      'last_error': lastError,
      'created_at_ms': createdAtMs,
      'updated_at_ms': updatedAtMs,
    };
  }

  OfflineTrack copyWith({
    String? title,
    String? artist,
    String? remoteAudioUrl,
    String? localFilePath,
    String? coverImageUrl,
    List<String>? coverImageUrls,
    String? videoUrl,
    int? durationSeconds,
    String? source,
    OfflineDownloadStatus? status,
    double? downloadProgress,
    int? retryCount,
    int? fileSizeBytes,
    String? lastError,
    int? createdAtMs,
    int? updatedAtMs,
    bool clearLocalFilePath = false,
    bool clearLastError = false,
  }) {
    return OfflineTrack(
      trackId: trackId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      remoteAudioUrl: remoteAudioUrl ?? this.remoteAudioUrl,
      localFilePath:
          clearLocalFilePath ? null : (localFilePath ?? this.localFilePath),
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      coverImageUrls: coverImageUrls ?? this.coverImageUrls,
      videoUrl: videoUrl ?? this.videoUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      source: source ?? this.source,
      status: status ?? this.status,
      downloadProgress: (downloadProgress ?? this.downloadProgress).clamp(0.0, 1.0),
      retryCount: retryCount ?? this.retryCount,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

class OfflineStorageStats {
  final int usedBytes;
  final int? freeBytes;
  final int? totalBytes;

  const OfflineStorageStats({
    required this.usedBytes,
    required this.freeBytes,
    required this.totalBytes,
  });
}

class OfflineDownloadsState {
  final bool initialized;
  final List<OfflineTrack> tracks;
  final String? activeTrackId;
  final int usedBytes;
  final int? freeBytes;
  final int? totalBytes;

  const OfflineDownloadsState({
    required this.initialized,
    required this.tracks,
    required this.activeTrackId,
    required this.usedBytes,
    required this.freeBytes,
    required this.totalBytes,
  });

  factory OfflineDownloadsState.initial() => const OfflineDownloadsState(
        initialized: false,
        tracks: [],
        activeTrackId: null,
        usedBytes: 0,
        freeBytes: null,
        totalBytes: null,
      );

  OfflineDownloadsState copyWith({
    bool? initialized,
    List<OfflineTrack>? tracks,
    String? activeTrackId,
    int? usedBytes,
    int? freeBytes,
    int? totalBytes,
    bool clearActiveTrackId = false,
    bool clearFreeBytes = false,
    bool clearTotalBytes = false,
  }) {
    return OfflineDownloadsState(
      initialized: initialized ?? this.initialized,
      tracks: tracks ?? this.tracks,
      activeTrackId:
          clearActiveTrackId ? null : (activeTrackId ?? this.activeTrackId),
      usedBytes: usedBytes ?? this.usedBytes,
      freeBytes: clearFreeBytes ? null : (freeBytes ?? this.freeBytes),
      totalBytes: clearTotalBytes ? null : (totalBytes ?? this.totalBytes),
    );
  }

  OfflineTrack? byTrackId(String trackId) {
    final key = trackId.trim();
    if (key.isEmpty) {
      return null;
    }
    for (final track in tracks) {
      if (track.trackId == key) {
        return track;
      }
    }
    return null;
  }
}
