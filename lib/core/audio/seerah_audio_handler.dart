import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../utils/media_url.dart';
import '../offline/offline_db.dart';
import 'play_event_api.dart';
import 'playback_activity_bus.dart';

class SeerahAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  static const String actionLoadTrack = 'loadTrack';
  static const String actionUpdateQueue = 'updateQueue';
  static const String actionDismissPlayer = 'dismissPlayer';
  static const String actionFlushProgress = 'flushProgress';
  static const String actionApplyPlaybackSettings = 'applyPlaybackSettings';
  static const String _fallbackAudioUrl =
      'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
  static const MethodChannel _nowPlayingChannel =
      MethodChannel('com.seerahpod.app/now_playing');

  final AudioPlayer _player = AudioPlayer();
  late final Future<AudioSession> _audioSessionReady;
  List<MediaItem> _trackQueue = const [];
  int _trackQueueIndex = -1;
  final _positionController = StreamController<Duration>.broadcast();
  String? _lastLoggedTrackId;
  bool _lastPlaying = false;
  AudioProcessingState _lastProcessingState = AudioProcessingState.idle;
  String? _accessToken;
  Timer? _progressHeartbeatTimer;
  String? _lastProgressEventTrackId;
  int _lastProgressEventSecond = -1;
  DateTime? _lastProgressEventAt;
  double _playbackSpeed = 1.0;
  bool _autoPlayNext = true;
  String? _repeatSingleTrackKey;
  int _trackLoadRequestId = 0;
  bool _isApplyingTrackLoad = false;
  bool _isSkipping = false;
  Future<void>? _pendingTrackLoad;
  bool _resumeAfterLoad = false;
  Stream<Duration> get positionStream => _positionController.stream;

  SeerahAudioHandler() {
    _audioSessionReady = _init();
    _player.playbackEventStream.listen(_broadcastState);
    _player.positionStream.listen(_positionController.add);
    _player.durationStream.listen(_syncDurationFromPlayer);
  }

  Future<AudioSession> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    return session;
  }

  Future<void> _activateAudioSession() async {
    final session = await _audioSessionReady;
    await session.setActive(true);
  }

  Future<void> _publishNowPlaying({MediaItem? item}) async {
    if (!Platform.isIOS) return;
    MediaItem? current = item;
    try {
      current ??= mediaItem.value;
    } catch (_) {}
    if (current == null) return;
    try {
      await _nowPlayingChannel.invokeMethod<void>('update', {
        'title': current.title,
        'artist': current.artist ?? 'Seerah Pod',
        'duration': (current.duration ?? _player.duration ?? Duration.zero)
                .inMilliseconds /
            1000.0,
        'position': _player.position.inMilliseconds / 1000.0,
        'playing': _player.playing,
      });
    } catch (error) {
      debugPrint('[NowPlaying] native update failed: $error');
    }
  }

  bool _hasValidUrl(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(raw);
    return uri != null && uri.hasScheme;
  }

  bool _hasNetworkUrl(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  String _shortenForLog(String? value, {int max = 120}) {
    final raw = (value ?? '').trim();
    if (raw.length <= max) {
      return raw;
    }
    return '${raw.substring(0, max)}...';
  }

  Duration? _toDuration(dynamic value) {
    if (value is int) {
      return Duration(seconds: value);
    }
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) {
        return Duration(seconds: parsed);
      }
    }
    return null;
  }

  int _toInt(dynamic value, {required int fallback}) {
    if (value is int) {
      return value;
    }
    if (value is String) {
      return int.tryParse(value) ?? fallback;
    }
    return fallback;
  }

  List<String> _toStringList(dynamic value) {
    if (value is! List) {
      return const [];
    }
    final values = <String>[];
    for (final entry in value) {
      final parsed = (entry ?? '').toString().trim();
      if (parsed.isNotEmpty && !values.contains(parsed)) {
        values.add(parsed);
      }
    }
    return values;
  }

  MediaItem _buildMediaItem({
    required String title,
    required String artist,
    String? audioUrl,
    String? videoUrl,
    String? coverImageUrl,
    List<String> coverImageUrls = const [],
    Duration? duration,
    String? trackId,
    String? source,
  }) {
    final safeTitle = title.trim().isEmpty ? 'Untitled' : title.trim();
    final safeArtist =
        artist.trim().isEmpty ? 'Unknown speaker' : artist.trim();
    final resolvedVideoUrl = _hasValidUrl(videoUrl) ? videoUrl!.trim() : null;
    final resolvedAudioUrl =
        _hasValidUrl(audioUrl) ? audioUrl!.trim() : _fallbackAudioUrl;
    final resolvedCoverUrls = resolveMediaUrls(coverImageUrls);
    final resolvedCoverUrl = resolvedCoverUrls.isNotEmpty
        ? resolvedCoverUrls.first
        : (_hasNetworkUrl(coverImageUrl) ? coverImageUrl!.trim() : null);
    final resolvedCoverUri =
        resolvedCoverUrl == null ? null : Uri.parse(resolvedCoverUrl);
    return MediaItem(
      id: resolvedAudioUrl,
      album: 'Seerah Pod',
      title: safeTitle,
      artist: safeArtist,
      duration: duration,
      artUri: resolvedCoverUri,
      extras: <String, dynamic>{
        if ((trackId ?? '').trim().isNotEmpty) 'trackId': trackId!.trim(),
        if ((source ?? '').trim().isNotEmpty)
          'source': source!.trim().toLowerCase(),
        if (resolvedVideoUrl != null) 'videoUrl': resolvedVideoUrl,
        if (resolvedCoverUrls.isNotEmpty) 'coverImageUrls': resolvedCoverUrls,
      },
    );
  }

  Future<void> _setActiveTrack(MediaItem item, int requestId) async {
    await _activateAudioSession();
    final effectiveSource = await _resolvePlaybackSource(item);
    await _player.pause();
    // Publish metadata before waiting for the remote source to load. iOS uses
    // this stream to create its Lock Screen / Control Center Now Playing card.
    if (requestId != _trackLoadRequestId) return;
    mediaItem.add(item);
    unawaited(_publishNowPlaying(item: item));
    try {
      playbackState.add(
        playbackState.value.copyWith(
          controls: const [
            MediaControl.skipToPrevious,
            MediaControl.pause,
            MediaControl.skipToNext,
          ],
          systemActions: const {MediaAction.seek},
          processingState: AudioProcessingState.loading,
          updatePosition: Duration.zero,
          bufferedPosition: Duration.zero,
          queueIndex:
              _trackQueueIndex >= 0 && _trackQueueIndex < _trackQueue.length
                  ? _trackQueueIndex
                  : null,
        ),
      );
    } catch (_) {}
    Duration? loadedDuration;
    var activeSourceItem = item;
    try {
      loadedDuration = await _player.setAudioSource(
        AudioSource.uri(Uri.parse(effectiveSource)),
      );
    } catch (_) {
      if (requestId != _trackLoadRequestId) return;
      loadedDuration = await _player.setAudioSource(
        AudioSource.uri(Uri.parse(_fallbackAudioUrl)),
      );
      activeSourceItem = item.copyWith(id: _fallbackAudioUrl);
    }
    await _applyPlaybackRate();
    await _player.seek(Duration.zero);
    if (requestId != _trackLoadRequestId) return;
    final activeItem =
        activeSourceItem.copyWith(duration: loadedDuration ?? item.duration);
    mediaItem.add(activeItem);
    _updateQueueDuration(activeItem);
    unawaited(_publishNowPlaying(item: activeItem));
    await _syncRepeatModeForActiveItem(activeItem);
  }

  Future<void> _applyActiveTrackFromQueue({bool keepPlayingState = false}) {
    _trackLoadRequestId += 1;
    _resumeAfterLoad = keepPlayingState &&
        (_player.playing || (_isApplyingTrackLoad && _resumeAfterLoad));
    if (_isApplyingTrackLoad) return _pendingTrackLoad!;
    final completion = Completer<void>();
    _pendingTrackLoad = completion.future;
    _isApplyingTrackLoad = true;
    unawaited(_drainTrackLoads(completion));
    return completion.future;
  }

  Future<void> _drainTrackLoads(Completer<void> completion) async {
    try {
      var appliedRequestId = 0;
      while (appliedRequestId != _trackLoadRequestId) {
        appliedRequestId = _trackLoadRequestId;
        if (_trackQueueIndex < 0 || _trackQueueIndex >= _trackQueue.length) {
          break;
        }
        final target = _trackQueue[_trackQueueIndex];
        debugPrint(
          '[Skip] loading index=$_trackQueueIndex title="${target.title}" requestId=$appliedRequestId',
        );
        try {
          await _setActiveTrack(target, appliedRequestId);
        } catch (_) {
          if (appliedRequestId == _trackLoadRequestId) rethrow;
        }
      }
      if (_resumeAfterLoad && _trackQueue.isNotEmpty) {
        unawaited(_player.play());
      }
      completion.complete();
    } catch (error, stack) {
      await _player.pause();
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
        playing: false,
        errorCode: 1,
        errorMessage: 'Unable to play this track.',
      ));
      completion.completeError(error, stack);
    } finally {
      _isApplyingTrackLoad = false;
      _pendingTrackLoad = null;
    }
  }

  Future<String> _resolvePlaybackSource(MediaItem item) async {
    final trackId = (item.extras?['trackId'] ?? '').toString().trim();
    if (trackId.isEmpty) {
      return item.id;
    }
    try {
      final offlineTrack = await OfflineTracksDatabase.instance.getTrackById(
        trackId,
      );
      final localPath = (offlineTrack?.localFilePath ?? '').trim();
      if (localPath.isNotEmpty && File(localPath).existsSync()) {
        final localUri = Uri.file(localPath).toString();
        debugPrint(
          '[AudioLoad] resolved local source for trackId="$trackId" | file="$localPath"',
        );
        return localUri;
      }
    } catch (error) {
      debugPrint(
        '[AudioLoad] offline source resolve failed for trackId="$trackId" | error=$error',
      );
    }
    return item.id;
  }

  Future<void> _applyPlaybackSettings(Map<String, dynamic> payload) async {
    if (payload.containsKey('playbackSpeed')) {
      final parsed = payload['playbackSpeed'];
      final speed = parsed is num
          ? parsed.toDouble()
          : double.tryParse((parsed ?? '').toString()) ?? 1.0;
      _playbackSpeed = speed.clamp(0.25, 2.0);
      try {
        await _applyPlaybackRate();
      } catch (_) {}
    }
    if (payload.containsKey('autoPlayNext')) {
      _autoPlayNext = payload['autoPlayNext'] == true;
    }
    if (payload.containsKey('backgroundPlayEnabled')) {
      // Consumed by app lifecycle logic; handler does not need local toggle state.
    }
  }

  Future<void> _maybeAutoPlayNextOnCompletion() async {
    if (_isSkipping || _isApplyingTrackLoad || _isSingleTrackRepeatEnabled) {
      return;
    }
    if (!_autoPlayNext) {
      return;
    }
    if (_trackQueue.isEmpty || _trackQueueIndex < 0) {
      return;
    }
    if (_trackQueueIndex >= _trackQueue.length - 1) {
      return;
    }
    await skipToNext();
    unawaited(_player.play());
  }

  Future<void> _setQueueAndLoad({
    required List<MediaItem> tracks,
    required int index,
  }) async {
    if (tracks.isEmpty) {
      return;
    }
    final safeIndex = index.clamp(0, tracks.length - 1);
    _trackQueue = List<MediaItem>.unmodifiable(tracks);
    _trackQueueIndex = safeIndex;
    queue.add(_trackQueue);
    await _applyActiveTrackFromQueue();
  }

  bool get _isSingleTrackRepeatEnabled =>
      (_repeatSingleTrackKey ?? '').trim().isNotEmpty;

  AudioServiceRepeatMode get _currentRepeatMode => _isSingleTrackRepeatEnabled
      ? AudioServiceRepeatMode.one
      : AudioServiceRepeatMode.none;

  String _repeatKeyForItem(MediaItem item) {
    final trackId = (item.extras?['trackId'] ?? '').toString().trim();
    if (trackId.isNotEmpty) {
      return trackId;
    }
    return item.id.trim();
  }

  void _emitRepeatModeState() {
    try {
      playbackState.add(
        playbackState.value.copyWith(
          repeatMode: _currentRepeatMode,
          queueIndex:
              _trackQueueIndex >= 0 && _trackQueueIndex < _trackQueue.length
                  ? _trackQueueIndex
                  : null,
        ),
      );
    } catch (_) {}
  }

  Future<void> _syncRepeatModeForActiveItem(MediaItem? item) async {
    if (!_isSingleTrackRepeatEnabled || item == null) {
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}
      _emitRepeatModeState();
      return;
    }

    final activeKey = _repeatKeyForItem(item);
    if (_repeatSingleTrackKey != activeKey) {
      _repeatSingleTrackKey = null;
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}
      _emitRepeatModeState();
      return;
    }

    try {
      await _player.setLoopMode(LoopMode.one);
    } catch (_) {}
    _emitRepeatModeState();
  }

  Future<void> _setQueueOnly({
    required List<MediaItem> tracks,
    required int index,
  }) async {
    if (tracks.isEmpty) {
      return;
    }
    final safeIndex = index.clamp(0, tracks.length - 1);
    _trackQueue = List<MediaItem>.unmodifiable(tracks);
    _trackQueueIndex = safeIndex;
    queue.add(_trackQueue);
    try {
      playbackState.add(
        playbackState.value.copyWith(
          queueIndex: _trackQueueIndex,
        ),
      );
    } catch (_) {}
  }

  List<MediaItem> _parseQueueTracks(dynamic queueRaw) {
    final queueTracks = <MediaItem>[];
    if (queueRaw is! List) {
      return queueTracks;
    }
    for (final entry in queueRaw) {
      final map = (entry as Map?)?.cast<String, dynamic>();
      if (map == null) {
        continue;
      }
      queueTracks.add(
        _buildMediaItem(
          title: (map['title'] ?? '').toString(),
          artist: (map['artist'] ?? '').toString(),
          audioUrl: map['audioUrl']?.toString(),
          videoUrl: map['videoUrl']?.toString(),
          coverImageUrl: map['coverImageUrl']?.toString(),
          coverImageUrls: _toStringList(map['coverImageUrls']),
          duration: _toDuration(map['durationSeconds']),
          trackId: (map['trackId'] ?? map['id'] ?? '').toString(),
          source: map['source']?.toString(),
        ),
      );
    }
    return queueTracks;
  }

  Future<void> loadTrack({
    required String title,
    required String artist,
    String? audioUrl,
    String? videoUrl,
    String? coverImageUrl,
    List<String> coverImageUrls = const [],
    Duration? duration,
    String? trackId,
    String? source,
    String? accessToken,
  }) async {
    final token = (accessToken ?? '').trim();
    if (token.isNotEmpty) {
      _accessToken = token;
    }
    final track = _buildMediaItem(
      title: title,
      artist: artist,
      audioUrl: audioUrl,
      videoUrl: videoUrl,
      coverImageUrl: coverImageUrl,
      coverImageUrls: coverImageUrls,
      duration: duration,
      trackId: trackId,
      source: source,
    );
    await _setQueueAndLoad(tracks: [track], index: 0);
  }

  void _updateQueueDuration(MediaItem current) {
    final index = _trackQueue.indexWhere(
      (item) => _repeatKeyForItem(item) == _repeatKeyForItem(current),
    );
    if (index < 0) return;
    final updated = List<MediaItem>.from(_trackQueue);
    updated[index] = updated[index].copyWith(duration: current.duration);
    _trackQueue = List<MediaItem>.unmodifiable(updated);
    queue.add(_trackQueue);
  }

  void _syncDurationFromPlayer(Duration? duration) {
    if (_isApplyingTrackLoad ||
        _isSkipping ||
        duration == null ||
        duration <= Duration.zero) {
      return;
    }
    final current = mediaItem.value;
    if (current == null || current.duration == duration) return;
    final updated = current.copyWith(duration: duration);
    mediaItem.add(updated);
    _updateQueueDuration(updated);
    unawaited(_publishNowPlaying(item: updated));
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == actionDismissPlayer) {
      await _recordCurrentProgressEvent(notifyUi: true, force: true);
      await _player.stop();
      _repeatSingleTrackKey = null;
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}
      _stopProgressHeartbeat();
      _trackQueue = const [];
      _trackQueueIndex = -1;
      queue.add(_trackQueue);
      mediaItem.add(null);
      if (Platform.isIOS) {
        unawaited(_nowPlayingChannel.invokeMethod<void>('clear'));
      }
      _lastLoggedTrackId = null;
      _lastPlaying = false;
      _lastProcessingState = AudioProcessingState.idle;
      _lastProgressEventTrackId = null;
      _lastProgressEventSecond = -1;
      _lastProgressEventAt = null;
      playbackState.add(
        playbackState.value.copyWith(
          controls: const [],
          processingState: AudioProcessingState.idle,
          playing: false,
          repeatMode: AudioServiceRepeatMode.none,
          updatePosition: Duration.zero,
          bufferedPosition: Duration.zero,
          queueIndex: null,
        ),
      );
      return true;
    }

    if (name == actionFlushProgress) {
      await _recordCurrentProgressEvent(notifyUi: true, force: true);
      return true;
    }

    if (name == actionApplyPlaybackSettings) {
      await _applyPlaybackSettings(extras ?? const <String, dynamic>{});
      return true;
    }

    if (name != actionLoadTrack && name != actionUpdateQueue) {
      return super.customAction(name, extras);
    }

    final payload = extras ?? const <String, dynamic>{};
    final queueRaw = payload['queue'];
    final queueIndexRaw = payload['queueIndex'];
    final queueTracks = _parseQueueTracks(queueRaw);
    final accessTokenRaw = (payload['accessToken'] ?? '').toString().trim();
    if (accessTokenRaw.isNotEmpty) {
      _accessToken = accessTokenRaw;
    }

    if (name == actionUpdateQueue) {
      if (queueTracks.isEmpty) {
        return false;
      }
      final target =
          _trackQueueIndex >= 0 && _trackQueueIndex < _trackQueue.length
              ? _trackQueue[_trackQueueIndex]
              : mediaItem.value;
      if (target == null) return false;
      final targetIndex = queueTracks.indexWhere(
        (item) => _repeatKeyForItem(item) == _repeatKeyForItem(target),
      );
      if (targetIndex < 0) return false;

      debugPrint(
        '[Skip] actionUpdateQueue | prevIndex=$_trackQueueIndex prevLen=${_trackQueue.length} -> newIndex=$targetIndex newLen=${queueTracks.length}',
      );
      await _setQueueOnly(tracks: queueTracks, index: targetIndex);
      return true;
    }

    final title = (payload['title'] ?? '').toString();
    final artist = (payload['artist'] ?? '').toString();
    final audioUrlRaw = payload['audioUrl'];
    final videoUrlRaw = payload['videoUrl'];
    final coverImageUrlRaw = payload['coverImageUrl'];
    final coverImageUrlsRaw = payload['coverImageUrls'];
    final durationRaw = payload['durationSeconds'];
    final trackIdRaw = payload['trackId'];
    final sourceRaw = payload['source'];
    debugPrint(
      '[AudioLoad] customAction="$name" | queueCount=${queueTracks.length} | trackId="${(trackIdRaw ?? '').toString()}" | audio="${_shortenForLog(audioUrlRaw?.toString())}" | video="${_shortenForLog(videoUrlRaw?.toString())}"',
    );

    if (queueTracks.isNotEmpty) {
      await _setQueueAndLoad(
        tracks: queueTracks,
        index: _toInt(queueIndexRaw, fallback: 0),
      );
    } else {
      await loadTrack(
        title: title,
        artist: artist,
        audioUrl: audioUrlRaw?.toString(),
        videoUrl: videoUrlRaw?.toString(),
        coverImageUrl: coverImageUrlRaw?.toString(),
        coverImageUrls: _toStringList(coverImageUrlsRaw),
        duration: _toDuration(durationRaw),
        trackId: trackIdRaw?.toString(),
        source: sourceRaw?.toString(),
        accessToken: accessTokenRaw,
      );
    }
    return true;
  }

  @override
  Future<void> play() async {
    await _activateAudioSession();
    unawaited(_player.play());
  }

  @override
  Future<void> setSpeed(double speed) async {
    _playbackSpeed = speed.clamp(0.25, 2.0);
    await _applyPlaybackRate();
  }

  @override
  Future<void> pause() async {
    _resumeAfterLoad = false;
    await _player.pause();
    await _recordCurrentProgressEvent(notifyUi: true, force: true);
  }

  @override
  Future<void> stop() async {
    await _recordCurrentProgressEvent(notifyUi: true, force: true);
    await _player.stop();
    _stopProgressHeartbeat();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    MediaItem? current;
    try {
      current = mediaItem.value;
    } catch (_) {
      current = null;
    }

    if (repeatMode == AudioServiceRepeatMode.one && current != null) {
      final key = _repeatKeyForItem(current);
      _repeatSingleTrackKey = key.isEmpty ? null : key;
    } else {
      _repeatSingleTrackKey = null;
    }
    await _syncRepeatModeForActiveItem(current);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_isSkipping) {
      debugPrint(
        '[Skip] skipToNext IGNORED (already skipping) | index=$_trackQueueIndex',
      );
      return;
    }
    if (_trackQueue.isEmpty || _trackQueueIndex >= _trackQueue.length - 1) {
      return;
    }
    debugPrint(
      '[Skip] skipToNext called | index $_trackQueueIndex -> ${_trackQueueIndex + 1}',
    );
    _isSkipping = true;
    try {
      _trackQueueIndex += 1;
      unawaited(_recordCurrentProgressEvent(notifyUi: true, force: true));
      await _applyActiveTrackFromQueue(keepPlayingState: true);
    } finally {
      _isSkipping = false;
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_isSkipping) {
      debugPrint(
        '[Skip] skipToPrevious IGNORED (already skipping) | index=$_trackQueueIndex',
      );
      return;
    }
    if (_trackQueue.isEmpty || _trackQueueIndex <= 0) {
      return;
    }
    debugPrint(
      '[Skip] skipToPrevious called | index $_trackQueueIndex -> ${_trackQueueIndex - 1}',
    );
    _isSkipping = true;
    try {
      _trackQueueIndex -= 1;
      unawaited(_recordCurrentProgressEvent(notifyUi: true, force: true));
      await _applyActiveTrackFromQueue(keepPlayingState: true);
    } finally {
      _isSkipping = false;
    }
  }

  void _broadcastState(PlaybackEvent event) {
    final processingState = _player.processingState;
    final mappedState = processingState == ProcessingState.idle
        ? AudioProcessingState.idle
        : processingState == ProcessingState.loading
            ? AudioProcessingState.loading
            : processingState == ProcessingState.buffering
                ? AudioProcessingState.buffering
                : processingState == ProcessingState.ready
                    ? AudioProcessingState.ready
                    : AudioProcessingState.completed;
    _syncProgressHeartbeat(mappedState);
    final transitionedToCompleted =
        _lastProcessingState != AudioProcessingState.completed &&
            mappedState == AudioProcessingState.completed;
    if (transitionedToCompleted) {
      Duration effectiveDuration = Duration.zero;
      try {
        effectiveDuration =
            mediaItem.value?.duration ?? _player.duration ?? Duration.zero;
      } catch (_) {
        effectiveDuration = _player.duration ?? Duration.zero;
      }
      final isNearNaturalEnd = effectiveDuration > const Duration(seconds: 1) &&
          _player.position >= effectiveDuration - const Duration(seconds: 1);
      if (isNearNaturalEnd) {
        unawaited(
          _recordCurrentProgressEvent(
            notifyUi: true,
            force: true,
            markCompleted: true,
          ),
        );
        unawaited(_maybeAutoPlayNextOnCompletion());
      }
    }
    _logPlaybackStart(mappedState);

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: mappedState,
        playing: _player.playing,
        repeatMode: _currentRepeatMode,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex:
            _trackQueueIndex >= 0 && _trackQueueIndex < _trackQueue.length
                ? _trackQueueIndex
                : null,
      ),
    );
    unawaited(_publishNowPlaying());
  }

  void _logPlaybackStart(AudioProcessingState mappedState) {
    MediaItem? current;
    try {
      current = mediaItem.value;
    } catch (_) {
      current = null;
    }

    final isReadyPlaying =
        _player.playing && mappedState == AudioProcessingState.ready;
    final currentTrackId = current?.id;
    final changedToReadyOrPlaying =
        !_lastPlaying || _lastProcessingState != AudioProcessingState.ready;
    final switchedTrack =
        currentTrackId != null && _lastLoggedTrackId != currentTrackId;
    final nearStart = _player.position <= const Duration(seconds: 2);

    if (isReadyPlaying &&
        current != null &&
        (switchedTrack || (changedToReadyOrPlaying && nearStart))) {
      final startedTrackId =
          (current.extras?['trackId'] ?? current.id).toString();
      PlaybackActivityBus.instance.notifyTrackStarted(startedTrackId);
      debugPrint(
        '[Audio] started | trackId="${current.id}" | title="${current.title}" | artist="${current.artist ?? "Unknown speaker"}"',
      );
      _lastLoggedTrackId = current.id;
      unawaited(_recordPlayEvent(current));
    }
    if (_lastPlaying &&
        !_player.playing &&
        current != null &&
        mappedState == AudioProcessingState.ready) {
      debugPrint(
        '[Audio] paused-unexpected | trackId="${current.id}" | pos=${_player.position.inMilliseconds}ms | buffered=${_player.bufferedPosition.inMilliseconds}ms',
      );
    }

    _lastPlaying = _player.playing;
    _lastProcessingState = mappedState;
  }

  void _syncProgressHeartbeat(AudioProcessingState mappedState) {
    final shouldRun =
        _player.playing && mappedState == AudioProcessingState.ready;
    if (!shouldRun) {
      _stopProgressHeartbeat();
      return;
    }
    _progressHeartbeatTimer ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_recordCurrentProgressEvent()),
    );
  }

  void _stopProgressHeartbeat() {
    _progressHeartbeatTimer?.cancel();
    _progressHeartbeatTimer = null;
  }

  String _resolvePlaySource(MediaItem item) {
    final raw = (item.extras?['source'] ?? '').toString().trim().toLowerCase();
    switch (raw) {
      case 'home':
      case 'search':
      case 'playlist':
      case 'recommended':
        return raw;
      default:
        return 'home';
    }
  }

  String _resolveDevicePlatform() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return 'ios';
    }
    return 'android';
  }

  Future<void> _recordPlayEvent(MediaItem item) async {
    final trackId = (item.extras?['trackId'] ?? '').toString().trim();
    final accessToken = (_accessToken ?? '').trim();
    if (trackId.isEmpty || accessToken.isEmpty) {
      return;
    }

    final totalDurationSeconds =
        (item.duration ?? _player.duration ?? Duration.zero).inSeconds;
    final safeTotalDuration =
        totalDurationSeconds <= 0 ? 1 : totalDurationSeconds;
    final playedSeconds =
        _player.position.inSeconds.clamp(0, safeTotalDuration);
    final completionPercentage = (playedSeconds / safeTotalDuration) * 100;

    final created = await PlayEventApi.instance.postPlayEvent(
      accessToken: accessToken,
      trackId: trackId,
      playedSeconds: playedSeconds,
      totalDuration: safeTotalDuration,
      completionPercentage: completionPercentage,
      source: _resolvePlaySource(item),
      devicePlatform: _resolveDevicePlatform(),
    );
    if (created) {
      _rememberProgressEvent(trackId: trackId, playedSeconds: playedSeconds);
      debugPrint(
        '[Audio] play-event logged | trackId="$trackId" | source="${_resolvePlaySource(item)}"',
      );
      PlaybackActivityBus.instance.notifyTrackPlayed();
    }
  }

  bool _shouldSkipProgressEvent({
    required String trackId,
    required int playedSeconds,
  }) {
    if (_lastProgressEventTrackId != trackId) {
      return false;
    }
    if (_lastProgressEventSecond < 0) {
      return false;
    }
    final deltaSeconds = (playedSeconds - _lastProgressEventSecond).abs();
    final now = DateTime.now();
    final elapsed = _lastProgressEventAt == null
        ? Duration.zero
        : now.difference(_lastProgressEventAt!);
    return deltaSeconds < 5 && elapsed < const Duration(seconds: 10);
  }

  void _rememberProgressEvent({
    required String trackId,
    required int playedSeconds,
  }) {
    _lastProgressEventTrackId = trackId;
    _lastProgressEventSecond = playedSeconds;
    _lastProgressEventAt = DateTime.now();
  }

  Future<void> _recordCurrentProgressEvent({
    bool notifyUi = false,
    bool force = false,
    bool markCompleted = false,
  }) async {
    MediaItem? current;
    try {
      current = mediaItem.value;
    } catch (_) {
      current = null;
    }
    if (current == null) {
      return;
    }

    final trackId = (current.extras?['trackId'] ?? '').toString().trim();
    final accessToken = (_accessToken ?? '').trim();
    if (trackId.isEmpty || accessToken.isEmpty) {
      return;
    }

    final totalDurationSeconds =
        (current.duration ?? _player.duration ?? Duration.zero).inSeconds;
    final safeTotalDuration =
        totalDurationSeconds <= 0 ? 1 : totalDurationSeconds;
    final rawPlayedSeconds =
        markCompleted ? safeTotalDuration : _player.position.inSeconds;
    final playedSeconds = rawPlayedSeconds.clamp(0, safeTotalDuration);
    final completionPercentage =
        markCompleted ? 100.0 : (playedSeconds / safeTotalDuration) * 100;

    if (!force &&
        _shouldSkipProgressEvent(
          trackId: trackId,
          playedSeconds: playedSeconds,
        )) {
      return;
    }

    final created = await PlayEventApi.instance.postPlayEvent(
      accessToken: accessToken,
      trackId: trackId,
      playedSeconds: playedSeconds,
      totalDuration: safeTotalDuration,
      completionPercentage: completionPercentage,
      source: _resolvePlaySource(current),
      devicePlatform: _resolveDevicePlatform(),
    );
    if (!created) {
      return;
    }

    _rememberProgressEvent(trackId: trackId, playedSeconds: playedSeconds);
    debugPrint(
      '[Audio] progress-event logged | trackId="$trackId" | played=$playedSeconds/$safeTotalDuration',
    );
    if (notifyUi) {
      PlaybackActivityBus.instance.notifyTrackPlayed();
    }
  }

  Future<void> disposeHandler() async {
    _stopProgressHeartbeat();
    await _player.dispose();
    await _positionController.close();
  }

  Future<void> _applyPlaybackRate() async {
    await _player.setSpeed(_playbackSpeed);
    try {
      // Keep pitch neutral while changing playback speed to reduce chipmunk/static artifacts.
      await _player.setPitch(1.0);
    } catch (_) {}
  }
}
