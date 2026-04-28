import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'offline_db.dart';
import 'offline_models.dart';
import 'offline_storage_channel.dart';

final offlineDownloadsControllerProvider =
    StateNotifierProvider<OfflineDownloadsController, OfflineDownloadsState>(
        (ref) {
  final controller = OfflineDownloadsController();
  ref.onDispose(() {
    unawaited(controller.disposeController());
  });
  unawaited(controller.initialize());
  return controller;
});

class OfflineDownloadsController extends StateNotifier<OfflineDownloadsState> {
  OfflineDownloadsController({
    Dio? dio,
    OfflineTracksDatabase? database,
    OfflineFileStore? fileStore,
    OfflineStorageChannel? storageChannel,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(minutes: 10),
              ),
            ),
        _database = database ?? OfflineTracksDatabase.instance,
        _fileStore = fileStore ?? OfflineFileStore.instance,
        _storageChannel = storageChannel ?? OfflineStorageChannel.instance,
        super(OfflineDownloadsState.initial());

  static const int _maxRetryCount = 3;
  static const int _lowStorageThresholdBytes = 50 * 1024 * 1024;
  static const Duration _progressPersistInterval = Duration(milliseconds: 250);

  final Dio _dio;
  final OfflineTracksDatabase _database;
  final OfflineFileStore _fileStore;
  final OfflineStorageChannel _storageChannel;
  final Queue<String> _queue = Queue<String>();
  final Map<String, DateTime> _lastPersistAtByTrackId = <String, DateTime>{};

  bool _disposed = false;
  bool _isProcessingQueue = false;
  CancelToken? _activeCancelToken;

  Future<void> initialize() async {
    if (_disposed) {
      return;
    }
    final tracks = await _database.listTracks();
    for (final track in tracks) {
      if (track.status == OfflineDownloadStatus.downloading ||
          track.status == OfflineDownloadStatus.queued) {
        _enqueueTrackId(track.trackId);
      }
    }
    await _reloadState();
    unawaited(_drainQueue());
  }

  Future<void> enqueue(OfflineDownloadRequest request) async {
    final trackId = request.trackId.trim();
    final audioUrl = request.audioUrl.trim();
    if (trackId.isEmpty || audioUrl.isEmpty) {
      return;
    }

    final existing = await _database.getTrackById(trackId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final localPath = existing?.localFilePath ??
        await _fileStore.buildLocalFilePath(
          trackId: trackId,
          remoteAudioUrl: audioUrl,
        );
    final alreadyCompleted =
        existing != null && await _isCompletedOnDisk(existing);
    final nextTrack = OfflineTrack(
      trackId: trackId,
      title: request.title.trim().isEmpty ? 'Untitled' : request.title.trim(),
      artist: request.artist.trim().isEmpty
          ? 'Unknown speaker'
          : request.artist.trim(),
      remoteAudioUrl: audioUrl,
      localFilePath: localPath,
      coverImageUrl: request.coverImageUrl?.trim().isEmpty ?? true
          ? null
          : request.coverImageUrl!.trim(),
      coverImageUrls: request.coverImageUrls,
      videoUrl: request.videoUrl?.trim().isEmpty ?? true
          ? null
          : request.videoUrl!.trim(),
      durationSeconds: request.durationSeconds,
      source: request.source?.trim().isEmpty ?? true
          ? null
          : request.source!.trim(),
      status: alreadyCompleted
          ? OfflineDownloadStatus.completed
          : OfflineDownloadStatus.queued,
      downloadProgress: alreadyCompleted
          ? 1.0
          : (existing?.downloadProgress ?? 0.0).clamp(0.0, 1.0),
      retryCount: alreadyCompleted ? 0 : (existing?.retryCount ?? 0),
      fileSizeBytes: existing?.fileSizeBytes,
      lastError: null,
      createdAtMs: existing?.createdAtMs ?? now,
      updatedAtMs: now,
    );

    await _database.upsertTrack(nextTrack);
    if (!alreadyCompleted) {
      _enqueueTrackId(trackId);
      unawaited(_drainQueue());
    }
    await _reloadState();
  }

  Future<void> retry(String trackId) async {
    final key = trackId.trim();
    if (key.isEmpty) {
      return;
    }
    final existing = await _database.getTrackById(key);
    if (existing == null) {
      return;
    }
    await _database.updateTrack(
      key,
      <String, dynamic>{
        'status': OfflineDownloadStatus.queued.value,
        'last_error': null,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
    );
    _enqueueTrackId(key);
    await _reloadState();
    unawaited(_drainQueue());
  }

  Future<void> remove(String trackId) async {
    final key = trackId.trim();
    if (key.isEmpty) {
      return;
    }
    final existing = await _database.getTrackById(key);
    if (existing == null) {
      return;
    }

    if (state.activeTrackId == key) {
      _activeCancelToken?.cancel('Removed by user');
    }
    _queue.removeWhere((entry) => entry == key);

    final localPath = existing.localFilePath;
    if (localPath != null && localPath.trim().isNotEmpty) {
      final file = File(localPath);
      final partFile = File(_fileStore.buildPartialFilePath(localPath));
      if (await file.exists()) {
        await file.delete();
      }
      if (await partFile.exists()) {
        await partFile.delete();
      }
    }

    await _database.deleteTrack(key);
    await _reloadState();
  }

  Future<void> clearCompleted() async {
    final tracks = await _database.listTracks();
    for (final track in tracks) {
      if (track.status != OfflineDownloadStatus.completed) {
        continue;
      }
      await remove(track.trackId);
    }
    await _reloadState();
  }

  Future<void> refresh() async {
    await _reloadState();
  }

  Future<void> disposeController() async {
    _disposed = true;
    _activeCancelToken?.cancel('Disposed');
    _activeCancelToken = null;
    _queue.clear();
    _dio.close(force: true);
  }

  void _enqueueTrackId(String trackId) {
    final key = trackId.trim();
    if (key.isEmpty) {
      return;
    }
    if (state.activeTrackId == key) {
      return;
    }
    if (_queue.contains(key)) {
      return;
    }
    _queue.add(key);
  }

  Future<void> _drainQueue() async {
    if (_isProcessingQueue || _disposed) {
      return;
    }
    _isProcessingQueue = true;
    try {
      while (_queue.isNotEmpty && !_disposed) {
        final trackId = _queue.removeFirst();
        await _downloadTrack(trackId);
      }
    } finally {
      _isProcessingQueue = false;
      if (!_disposed) {
        await _reloadState(clearActiveTrack: true);
      }
    }
  }

  Future<void> _downloadTrack(String trackId) async {
    final track = await _database.getTrackById(trackId);
    if (track == null) {
      return;
    }
    if (track.status == OfflineDownloadStatus.completed &&
        await _isCompletedOnDisk(track)) {
      return;
    }

    await _reloadState(activeTrackId: trackId);

    final lowStorage = await _isBelowLowStorageThreshold();
    if (lowStorage) {
      await _database.updateTrack(
        trackId,
        <String, dynamic>{
          'status': OfflineDownloadStatus.failed.value,
          'last_error': 'Low storage. At least 50 MB free space is required.',
          'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
        },
      );
      await _reloadState(activeTrackId: trackId);
      return;
    }

    final localFilePath = track.localFilePath ??
        await _fileStore.buildLocalFilePath(
          trackId: track.trackId,
          remoteAudioUrl: track.remoteAudioUrl,
        );
    final partPath = _fileStore.buildPartialFilePath(localFilePath);
    final partFile = File(partPath);
    final localFile = File(localFilePath);

    if (await localFile.exists()) {
      final size = await localFile.length();
      if (size > 0) {
        await _database.updateTrack(
          track.trackId,
          <String, dynamic>{
            'status': OfflineDownloadStatus.completed.value,
            'download_progress': 1.0,
            'retry_count': 0,
            'file_size_bytes': size,
            'local_file_path': localFilePath,
            'last_error': null,
            'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
          },
        );
        await _reloadState(activeTrackId: track.trackId);
        return;
      }
    }

    await _database.updateTrack(
      track.trackId,
      <String, dynamic>{
        'status': OfflineDownloadStatus.downloading.value,
        'local_file_path': localFilePath,
        'last_error': null,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
    );
    await _reloadState(activeTrackId: track.trackId);

    try {
      await _downloadFileWithResume(
        track: track.copyWith(localFilePath: localFilePath),
        localFile: localFile,
        partFile: partFile,
      );
      final size = await localFile.length();
      await _database.updateTrack(
        track.trackId,
        <String, dynamic>{
          'status': OfflineDownloadStatus.completed.value,
          'download_progress': 1.0,
          'retry_count': 0,
          'file_size_bytes': size,
          'local_file_path': localFile.path,
          'last_error': null,
          'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
        },
      );
    } catch (error) {
      if (_disposed) {
        return;
      }
      final latest = await _database.getTrackById(track.trackId) ?? track;
      final nextRetryCount = latest.retryCount + 1;
      final canRetry = nextRetryCount <= _maxRetryCount;
      await _database.updateTrack(
        track.trackId,
        <String, dynamic>{
          'status': canRetry
              ? OfflineDownloadStatus.queued.value
              : OfflineDownloadStatus.failed.value,
          'retry_count': nextRetryCount,
          'last_error': error.toString(),
          'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
        },
      );
      if (canRetry) {
        _enqueueTrackId(track.trackId);
      }
    } finally {
      await _reloadState(activeTrackId: track.trackId);
    }
  }

  Future<void> _downloadFileWithResume({
    required OfflineTrack track,
    required File localFile,
    required File partFile,
  }) async {
    var shouldForceFresh = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      var existingBytes = 0;
      if (shouldForceFresh && await partFile.exists()) {
        await partFile.delete();
      }
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }

      _activeCancelToken = CancelToken();
      final response = await _dio.download(
        track.remoteAudioUrl,
        partFile.path,
        options: Options(
          headers: existingBytes > 0
              ? <String, String>{'Range': 'bytes=$existingBytes-'}
              : null,
        ),
        cancelToken: _activeCancelToken,
        deleteOnError: false,
        fileAccessMode:
            existingBytes > 0 ? FileAccessMode.append : FileAccessMode.write,
        onReceiveProgress: (received, total) {
          final receivedBytes = received < 0 ? 0 : received;
          final expectedTotalBytes = total > 0 ? total + existingBytes : null;
          final progress = expectedTotalBytes == null || expectedTotalBytes <= 0
              ? state.byTrackId(track.trackId)?.downloadProgress ?? 0.0
              : (receivedBytes + existingBytes) / expectedTotalBytes;
          _updateTrackProgress(
            trackId: track.trackId,
            progress: progress.clamp(0.0, 0.9999),
            fileSizeBytes: expectedTotalBytes,
          );
        },
      );

      final statusCode = response.statusCode ?? 0;
      if (existingBytes > 0 &&
          statusCode == HttpStatus.ok &&
          !shouldForceFresh) {
        debugPrint(
          '[Offline] Range ignored by server for ${track.trackId}, retrying fresh download',
        );
        shouldForceFresh = true;
        continue;
      }
      break;
    }

    if (!await partFile.exists()) {
      throw StateError('Download failed: partial file is missing.');
    }
    if (await localFile.exists()) {
      await localFile.delete();
    }
    await partFile.rename(localFile.path);
  }

  Future<void> _updateTrackProgress({
    required String trackId,
    required double progress,
    required int? fileSizeBytes,
  }) async {
    if (_disposed) {
      return;
    }
    final now = DateTime.now();
    final lastPersistAt = _lastPersistAtByTrackId[trackId];
    final shouldPersist = lastPersistAt == null ||
        now.difference(lastPersistAt) >= _progressPersistInterval ||
        progress >= 0.99 ||
        progress <= 0.01;

    final tracks = state.tracks;
    final trackIndex = tracks.indexWhere((row) => row.trackId == trackId);
    if (trackIndex >= 0) {
      final updatedTrack = tracks[trackIndex].copyWith(
        status: OfflineDownloadStatus.downloading,
        downloadProgress: progress,
        fileSizeBytes: fileSizeBytes,
        updatedAtMs: now.millisecondsSinceEpoch,
      );
      final updatedTracks = List<OfflineTrack>.from(tracks);
      updatedTracks[trackIndex] = updatedTrack;
      state = state.copyWith(
        tracks: updatedTracks,
        activeTrackId: state.activeTrackId ?? trackId,
      );
    }

    if (!shouldPersist) {
      return;
    }
    _lastPersistAtByTrackId[trackId] = now;
    await _database.updateTrack(
      trackId,
      <String, dynamic>{
        'status': OfflineDownloadStatus.downloading.value,
        'download_progress': progress.clamp(0.0, 0.9999),
        'file_size_bytes': fileSizeBytes,
        'updated_at_ms': now.millisecondsSinceEpoch,
      },
    );
  }

  Future<void> _reloadState({
    String? activeTrackId,
    bool clearActiveTrack = false,
  }) async {
    if (_disposed) {
      return;
    }

    final tracks = await _database.listTracks();
    var usedBytes = 0;
    for (final track in tracks) {
      if (track.status != OfflineDownloadStatus.completed) {
        continue;
      }
      final path = (track.localFilePath ?? '').trim();
      if (path.isEmpty) {
        continue;
      }
      final file = File(path);
      if (await file.exists()) {
        usedBytes += await file.length();
      }
    }
    final stats = await _storageChannel.getStorageStats(usedBytes: usedBytes);

    state = state.copyWith(
      initialized: true,
      tracks: tracks,
      activeTrackId:
          clearActiveTrack ? null : (activeTrackId ?? state.activeTrackId),
      usedBytes: stats.usedBytes,
      freeBytes: stats.freeBytes,
      totalBytes: stats.totalBytes,
      clearActiveTrackId: clearActiveTrack,
      clearFreeBytes: stats.freeBytes == null,
      clearTotalBytes: stats.totalBytes == null,
    );
  }

  Future<bool> _isBelowLowStorageThreshold() async {
    final stats =
        await _storageChannel.getStorageStats(usedBytes: state.usedBytes);
    final freeBytes = stats.freeBytes;
    if (freeBytes == null) {
      return false;
    }
    return freeBytes < _lowStorageThresholdBytes;
  }

  Future<bool> _isCompletedOnDisk(OfflineTrack track) async {
    final path = (track.localFilePath ?? '').trim();
    if (path.isEmpty) {
      return false;
    }
    final file = File(path);
    if (!await file.exists()) {
      return false;
    }
    final size = await file.length();
    return size > 0;
  }
}
