import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/audio/audio_providers.dart';
import '../../../core/audio/seerah_audio_handler.dart';
import '../../../core/offline/offline_downloads_controller.dart';
import '../../../core/offline/offline_models.dart';
import '../../../core/paywall/playback_gate.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/media_url.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../library/data/library_models.dart';
import '../../library/presentation/library_providers.dart';
import '../../profile/presentation/playback_settings_providers.dart';
import 'player_track_data.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  final PlayerTrackData? track;

  const PlayerScreen({super.key, this.track});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  static const String _defaultArtworkAsset = 'assets/images/notilogo.png';
  static const List<double> _speedCycle = [
    0.25,
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];

  bool _showLyrics = false;
  bool _hasLoadedRouteTrack = false;
  VideoPlayerController? _videoController;
  StreamSubscription<MediaItem?>? _mediaItemSubscription;
  String? _activeVideoKey;
  Timer? _videoRetryTimer;
  Timer? _videoWatchdogTimer;
  bool _isVideoSyncInProgress = false;
  int _videoRetryAttempt = 0;
  String _lastVideoSignal = '';
  String _lastVideoStateLog = '';
  String? _activeLikeTrackId;
  bool _isTrackLiked = false;
  bool _isLikeLoading = false;
  bool _isLikeUpdating = false;

  @override
  void initState() {
    super.initState();
    _bindMediaItemStream();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRouteTrack();
      unawaited(_syncVideo(widget.track?.videoUrl));
      unawaited(_syncLikeStatusForTrack(_resolveCurrentTrackId(), force: true));
    });
  }

  @override
  void dispose() {
    _mediaItemSubscription?.cancel();
    _mediaItemSubscription = null;
    _videoRetryTimer?.cancel();
    _videoRetryTimer = null;
    _videoWatchdogTimer?.cancel();
    _videoWatchdogTimer = null;
    final controller = _videoController;
    _videoController = null;
    _activeVideoKey = null;
    _isVideoSyncInProgress = false;
    _videoRetryAttempt = 0;
    _lastVideoSignal = '';
    _lastVideoStateLog = '';
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track != widget.track) {
      _hasLoadedRouteTrack = false;
      _loadRouteTrack();
      unawaited(_syncVideo(widget.track?.videoUrl));
      unawaited(_syncLikeStatusForTrack(_resolveCurrentTrackId(), force: true));
    }
  }

  void _bindMediaItemStream() {
    final handler = ref.read(audioHandlerProvider);
    _mediaItemSubscription = handler.mediaItem.listen((item) {
      if (!mounted) {
        return;
      }
      final itemVideoUrlRaw =
          (item?.extras?['videoUrl'] ?? '').toString().trim();
      final routeVideoUrlRaw = (widget.track?.videoUrl ?? '').trim();
      final nextVideoRaw = item == null ? routeVideoUrlRaw : itemVideoUrlRaw;
      if (_lastVideoSignal != nextVideoRaw) {
        _lastVideoSignal = nextVideoRaw;
        _logVideo(
          'signal changed | extrasVideo="$itemVideoUrlRaw" | routeVideo="$routeVideoUrlRaw" | selected="$nextVideoRaw"',
        );
      }
      unawaited(_syncVideo(nextVideoRaw));
      final trackId =
          _resolveTrackId(mediaItem: item, routeTrack: widget.track);
      unawaited(_syncLikeStatusForTrack(trackId));
    });
  }

  void _scheduleVideoRetry(String key) {
    _videoRetryTimer?.cancel();
    if (key.isEmpty || !mounted) {
      return;
    }
    _videoRetryAttempt += 1;
    _logVideo('retry scheduled #$_videoRetryAttempt in 2s for "$key"');
    _videoRetryTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) {
        return;
      }
      unawaited(_syncVideo(key));
    });
  }

  void _logVideo(String message) {
    debugPrint('[PlayerVideo] $message');
  }

  void _startVideoWatchdog() {
    _videoWatchdogTimer?.cancel();
    _videoWatchdogTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!mounted) {
        return;
      }
      final controller = _videoController;
      final key = (_activeVideoKey ?? '').trim();
      if (controller == null || key.isEmpty) {
        return;
      }
      final value = controller.value;
      final stateLog =
          'playing=${value.isPlaying} init=${value.isInitialized} buffering=${value.isBuffering} pos=${value.position.inMilliseconds} dur=${value.duration.inMilliseconds}';
      if (_lastVideoStateLog != stateLog) {
        _lastVideoStateLog = stateLog;
        _logVideo('watchdog state | $stateLog');
      }
      if (value.isInitialized && !value.isPlaying && !value.hasError) {
        try {
          await controller.setLooping(true);
          await controller.play();
          _logVideo('watchdog resumed playback for "$key"');
        } catch (error) {
          _logVideo('watchdog resume failed for "$key" | error=$error');
        }
      }
    });
  }

  Future<void> _loadRouteTrack() async {
    final routeTrack = widget.track;
    if (routeTrack == null || _hasLoadedRouteTrack) {
      return;
    }
    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked || !mounted) {
      return;
    }
    _hasLoadedRouteTrack = true;

    final handler = ref.read(audioHandlerProvider);
    final accessToken = ref.read(authControllerProvider).accessToken;
    _logVideo(
      'loadRouteTrack | id="${routeTrack.id}" | audio="${routeTrack.audioUrl ?? ''}" | video="${routeTrack.videoUrl ?? ''}"',
    );
    final queuePayload = routeTrack.queue
        ?.map((entry) => <String, dynamic>{
              'trackId': entry.id,
              'title': entry.title,
              'artist': entry.artist,
              'audioUrl': resolveMediaUrl(entry.audioUrl),
              'videoUrl': resolveMediaUrl(entry.videoUrl),
              'coverImageUrl': resolveMediaUrl(entry.coverImageUrl),
              'coverImageUrls': resolveMediaUrls(entry.coverImageUrls),
              'durationSeconds': entry.durationSeconds,
              'source': entry.source,
            })
        .toList(growable: false);

    try {
      await handler.customAction(
        SeerahAudioHandler.actionLoadTrack,
        <String, dynamic>{
          'trackId': routeTrack.id,
          'title': routeTrack.title,
          'artist': routeTrack.artist,
          'audioUrl': resolveMediaUrl(routeTrack.audioUrl),
          'videoUrl': resolveMediaUrl(routeTrack.videoUrl),
          'coverImageUrl': resolveMediaUrl(routeTrack.coverImageUrl),
          'coverImageUrls': resolveMediaUrls(routeTrack.coverImageUrls),
          'durationSeconds': routeTrack.durationSeconds,
          'source': routeTrack.source,
          'accessToken': accessToken,
          if (queuePayload != null && queuePayload.isNotEmpty)
            'queue': queuePayload,
          if (routeTrack.queueIndex != null)
            'queueIndex': routeTrack.queueIndex,
        },
      );
      final resumeSeconds = routeTrack.initialPositionSeconds;
      if (resumeSeconds != null && resumeSeconds > 0) {
        await handler.seek(Duration(seconds: resumeSeconds));
      }
    } catch (_) {}
  }

  Future<void> _syncVideo(String? rawVideoUrl) async {
    final key = (rawVideoUrl ?? '').trim();
    final isSameKey = _activeVideoKey == key;
    if (key.isEmpty) {
      _logVideo('sync clearing video: empty video url');
      final previous = _videoController;
      _videoController = null;
      _activeVideoKey = key;
      _isVideoSyncInProgress = false;
      _videoRetryAttempt = 0;
      _videoRetryTimer?.cancel();
      _videoRetryTimer = null;
      _videoWatchdogTimer?.cancel();
      _videoWatchdogTimer = null;
      if (previous != null) {
        await previous.dispose();
      }
      if (mounted) {
        setState(() {});
      }
      return;
    }

    if (isSameKey) {
      final current = _videoController;
      if (_isVideoSyncInProgress) {
        _logVideo('sync skipped: already in progress for "$key"');
        return;
      }
      if (current != null && current.value.isInitialized) {
        await current.setLooping(true);
        if (!current.value.isPlaying) {
          _logVideo('restarting paused loop for "$key"');
          await current.play();
        }
        _startVideoWatchdog();
        _logVideo('sync no-op: active initialized controller for "$key"');
        return;
      }
      _logVideo('same key without ready controller, reinitializing "$key"');
    } else {
      _logVideo('switching video key to "$key"');
    }

    _activeVideoKey = key;
    final previous = _videoController;
    _videoController = null;
    if (!isSameKey) {
      _videoRetryAttempt = 0;
    }
    _videoRetryTimer?.cancel();
    _videoRetryTimer = null;
    if (mounted) {
      setState(() {});
    }
    if (previous != null) {
      await previous.dispose();
    }
    _videoWatchdogTimer?.cancel();
    _videoWatchdogTimer = null;

    _isVideoSyncInProgress = true;
    final candidates = resolveMediaUrlCandidates(key);
    if (candidates.isEmpty) {
      _logVideo('no candidates resolved for "$key"');
      _isVideoSyncInProgress = false;
      _scheduleVideoRetry(key);
      if (mounted) {
        setState(() {});
      }
      return;
    }
    _logVideo('candidates for "$key": ${candidates.join(" | ")}');
    for (final candidate in candidates) {
      final uri = Uri.tryParse(candidate);
      if (uri == null || !uri.hasScheme) {
        _logVideo('invalid candidate skipped: "$candidate"');
        continue;
      }
      final controller = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: true,
        ),
      );
      _videoController = controller;
      try {
        _logVideo('initializing candidate: "$candidate"');
        await controller.initialize().timeout(const Duration(seconds: 6));
        final size = controller.value.size;
        if (size.width <= 1 || size.height <= 1) {
          throw StateError('Invalid video dimensions');
        }
        await controller.setLooping(true);
        await controller.setVolume(0.0);
        await controller.play();
        if (!mounted || _videoController != controller) {
          _logVideo('controller replaced/disposed before ready: "$candidate"');
          await controller.dispose();
          _isVideoSyncInProgress = false;
          return;
        }
        _logVideo(
          'video ready: "$candidate" (${size.width.toStringAsFixed(0)}x${size.height.toStringAsFixed(0)})',
        );
        _startVideoWatchdog();
        setState(() {});
        _isVideoSyncInProgress = false;
        return;
      } catch (error) {
        _logVideo('candidate failed: "$candidate" | error=$error');
        if (_videoController == controller) {
          _videoController = null;
        }
        await controller.dispose();
      }
    }

    _isVideoSyncInProgress = false;
    _logVideo('all candidates failed for "$key"');
    _scheduleVideoRetry(key);
    if (mounted) {
      setState(() {});
    }
  }

  MediaItem? _safeCurrentMediaItem(AudioHandler handler) {
    try {
      return handler.mediaItem.value;
    } catch (_) {
      return null;
    }
  }

  String _resolveTrackId({
    required MediaItem? mediaItem,
    required PlayerTrackData? routeTrack,
  }) {
    final mediaTrackId =
        (mediaItem?.extras?['trackId'] ?? '').toString().trim();
    if (mediaTrackId.isNotEmpty) {
      return mediaTrackId;
    }
    final routeTrackId = (routeTrack?.id ?? '').toString().trim();
    return routeTrackId;
  }

  String _resolveCurrentTrackId() {
    final handler = ref.read(audioHandlerProvider);
    final currentItem = _safeCurrentMediaItem(handler);
    return _resolveTrackId(mediaItem: currentItem, routeTrack: widget.track);
  }

  Future<void> _syncLikeStatusForTrack(
    String? rawTrackId, {
    bool force = false,
  }) async {
    final trackId = (rawTrackId ?? '').trim();
    if (trackId.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _activeLikeTrackId = null;
        _isTrackLiked = false;
        _isLikeLoading = false;
        _isLikeUpdating = false;
      });
      return;
    }

    if (!force &&
        _activeLikeTrackId == trackId &&
        !_isLikeLoading &&
        !_isLikeUpdating) {
      return;
    }

    final accessToken = ref.read(authControllerProvider).accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _activeLikeTrackId = trackId;
        _isTrackLiked = false;
        _isLikeLoading = false;
        _isLikeUpdating = false;
      });
      return;
    }

    if (mounted) {
      setState(() {
        _activeLikeTrackId = trackId;
        _isLikeLoading = true;
        _isLikeUpdating = false;
      });
    }
    try {
      final payload = await ref.read(authApiProvider).getUserTrackLikeStatus(
            accessToken: accessToken,
            trackId: trackId,
          );
      final isLiked = payload['is_liked'] == true;
      if (!mounted || _activeLikeTrackId != trackId) {
        return;
      }
      setState(() {
        _isTrackLiked = isLiked;
        _isLikeLoading = false;
      });
    } catch (_) {
      if (!mounted || _activeLikeTrackId != trackId) {
        return;
      }
      setState(() {
        _isLikeLoading = false;
      });
    }
  }

  Future<void> _toggleLikeStatus() async {
    final trackId = _resolveCurrentTrackId();
    if (trackId.isEmpty || _isLikeLoading || _isLikeUpdating) {
      return;
    }

    final accessToken = ref.read(authControllerProvider).accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to like songs.')),
      );
      return;
    }

    final nextLiked = !_isTrackLiked;
    setState(() {
      _activeLikeTrackId = trackId;
      _isTrackLiked = nextLiked;
      _isLikeUpdating = true;
    });

    try {
      final payload = await ref.read(authApiProvider).setUserTrackLike(
            accessToken: accessToken,
            trackId: trackId,
            isLiked: nextLiked,
          );
      final confirmedLiked = payload['is_liked'] == true;
      if (!mounted || _activeLikeTrackId != trackId) {
        return;
      }
      setState(() {
        _isTrackLiked = confirmedLiked;
        _isLikeUpdating = false;
      });
      ref.invalidate(libraryTopPlaylistsProvider);
      ref.invalidate(libraryPlaylistTracksProvider(likedSongsPlaylistId));
    } catch (_) {
      if (!mounted || _activeLikeTrackId != trackId) {
        return;
      }
      setState(() {
        _isTrackLiked = !nextLiked;
        _isLikeUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Unable to update liked songs right now.')),
      );
    }
  }

  Future<void> _togglePlaybackWithPaywallGuard() async {
    final handler = ref.read(audioHandlerProvider);
    PlaybackState? state;
    try {
      state = handler.playbackState.value;
    } catch (_) {
      state = null;
    }

    if (state?.playing == true) {
      await handler.pause();
      return;
    }

    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked) {
      return;
    }
    await handler.play();
  }

  Future<void> _toggleSingleTrackLoop({
    required bool isLoopEnabled,
  }) async {
    final handler = ref.read(audioHandlerProvider);
    try {
      await handler.setRepeatMode(
        isLoopEnabled
            ? AudioServiceRepeatMode.none
            : AudioServiceRepeatMode.one,
      );
    } catch (_) {}
  }

  void _toggleSpeed() {
    final settings = ref.read(playbackSettingsControllerProvider).settings;
    final current = settings.playbackSpeed;
    var currentIndex =
        _speedCycle.indexWhere((value) => (value - current).abs() < 0.01);
    if (currentIndex < 0) {
      final fallbackIndex = _speedCycle.indexWhere((value) => value >= current);
      currentIndex = fallbackIndex < 0 ? _speedCycle.length - 1 : fallbackIndex;
    }
    final next = _speedCycle[(currentIndex + 1) % _speedCycle.length];
    unawaited(
      ref
          .read(playbackSettingsControllerProvider.notifier)
          .updatePlaybackSpeed(next),
    );
  }

  String _formatSpeedLabel(double speed) {
    if (speed == speed.roundToDouble()) {
      return '${speed.toStringAsFixed(0)}x';
    }
    return '${speed.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\\.$'), '')}x';
  }

  String _formatDuration(Duration? duration) {
    if (duration == null || duration <= Duration.zero) {
      return '';
    }
    return '${duration.inMinutes} min';
  }

  OfflineDownloadRequest? _buildDownloadRequest({
    required PlayerTrackData? routeTrack,
    required MediaItem? mediaItem,
  }) {
    final resolvedTrackId =
        (mediaItem?.extras?['trackId'] ?? routeTrack?.id ?? '')
            .toString()
            .trim();
    final resolvedAudioUrl =
        (mediaItem?.id ?? resolveMediaUrl(routeTrack?.audioUrl) ?? '').trim();
    if (resolvedTrackId.isEmpty || resolvedAudioUrl.isEmpty) {
      return null;
    }
    final coverImageUrls =
        ((mediaItem?.extras?['coverImageUrls'] as List?) ?? const <Object?>[])
            .map((entry) => (entry ?? '').toString().trim())
            .where((entry) => entry.isNotEmpty)
            .toList(growable: false);
    final mediaCover = mediaItem?.artUri?.toString();
    final routeCover = resolveMediaUrl(routeTrack?.coverImageUrl);
    final mediaVideo = (mediaItem?.extras?['videoUrl'] ?? '').toString().trim();
    final routeVideo = resolveMediaUrl(routeTrack?.videoUrl);
    final durationSeconds =
        mediaItem?.duration?.inSeconds ?? routeTrack?.durationSeconds;
    final source = (mediaItem?.extras?['source'] ?? routeTrack?.source ?? '')
        .toString()
        .trim();
    return OfflineDownloadRequest(
      trackId: resolvedTrackId,
      title: (mediaItem?.title ?? routeTrack?.title ?? 'Untitled').trim(),
      artist:
          (mediaItem?.artist ?? routeTrack?.artist ?? 'Unknown speaker').trim(),
      audioUrl: resolvedAudioUrl,
      coverImageUrl: mediaCover?.trim().isNotEmpty == true
          ? mediaCover!.trim()
          : routeCover,
      coverImageUrls: coverImageUrls.isNotEmpty
          ? coverImageUrls
          : resolveMediaUrls(routeTrack?.coverImageUrls ?? const <String>[]),
      videoUrl: mediaVideo.isNotEmpty ? mediaVideo : routeVideo,
      durationSeconds: durationSeconds,
      source: source.isEmpty ? null : source,
    );
  }

  Future<void> _handleDownloadTap({
    required OfflineDownloadRequest? request,
    required OfflineTrack? currentTrack,
  }) async {
    if (request == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Track details are not ready yet.')),
      );
      return;
    }
    final notifier = ref.read(offlineDownloadsControllerProvider.notifier);
    if (currentTrack?.status == OfflineDownloadStatus.completed) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Already downloaded for offline playback.')),
      );
      return;
    }
    if (currentTrack?.status == OfflineDownloadStatus.failed) {
      await notifier.retry(request.trackId);
    } else {
      await notifier.enqueue(request);
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Offline download queued: ${request.title}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.watch(audioHandlerProvider);
    final offlineState = ref.watch(offlineDownloadsControllerProvider);
    final speed =
        ref.watch(playbackSettingsControllerProvider).settings.playbackSpeed;
    final routeTrack = widget.track;
    final fallbackTitle = routeTrack?.title ?? 'Hidden Frequencies';
    final fallbackArtist = routeTrack?.artist ?? 'Signal Lab';
    final fallbackArtworkUrl = routeTrack?.coverImageUrl;
    final fallbackArtworkUrls = routeTrack?.coverImageUrls ?? const <String>[];
    final fallbackDuration = routeTrack?.durationSeconds == null
        ? null
        : Duration(seconds: routeTrack!.durationSeconds!);
    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Column(
              children: [
                _TopBar(
                  title: 'Now Playing',
                  onBack: () {
                    final router = GoRouter.of(context);
                    if (router.canPop()) {
                      router.pop();
                      return;
                    }
                    context.go(AppRoutes.profile);
                  },
                  onSupportChat: () => context.push(AppRoutes.supportChat),
                  onLikeTap: _toggleLikeStatus,
                  isLiked: _isTrackLiked,
                  isLikeBusy: _isLikeLoading || _isLikeUpdating,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    children: [
                      const SizedBox(height: 8),
                      StreamBuilder<MediaItem?>(
                        stream: handler.mediaItem,
                        builder: (context, snapshot) {
                          final item = snapshot.data;
                          final title = item?.title ?? fallbackTitle;
                          final artist = item?.artist ?? fallbackArtist;
                          final artworkUrl =
                              item?.artUri?.toString() ?? fallbackArtworkUrl;
                          final itemArtworkUrlsRaw =
                              (item?.extras?['coverImageUrls'] as List?)
                                      ?.map((entry) => (entry ?? '').toString())
                                      .where(
                                        (entry) => entry.trim().isNotEmpty,
                                      )
                                      .toList(growable: false) ??
                                  const <String>[];
                          final artworkUrls = itemArtworkUrlsRaw.isEmpty
                              ? fallbackArtworkUrls
                              : itemArtworkUrlsRaw;
                          final itemVideoUrlRaw =
                              (item?.extras?['videoUrl'] ?? '')
                                  .toString()
                                  .trim();
                          final videoRaw = item == null
                              ? routeTrack?.videoUrl
                              : itemVideoUrlRaw;
                          final duration = item?.duration ?? fallbackDuration;
                          final durationLabel = _formatDuration(duration);
                          return Column(
                            children: [
                              _ArtworkCard(
                                imageUrl: artworkUrl,
                                imageUrls: artworkUrls,
                                defaultArtworkAsset: _defaultArtworkAsset,
                                showVideo: (videoRaw ?? '').trim().isNotEmpty,
                                videoController: _videoController,
                              ),
                              const SizedBox(height: 22),
                              Text(
                                title,
                                style: AppTextStyles.brandTitle.copyWith(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                artist,
                                style: AppTextStyles.subtitle.copyWith(
                                  fontSize: 13,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                durationLabel.isEmpty
                                    ? 'Now playing'
                                    : 'Episode - $durationLabel',
                                style: AppTextStyles.subtitle
                                    .copyWith(fontSize: 11),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                      _ProgressBar(handler: handler),
                      const SizedBox(height: 18),
                      _PrimaryControls(
                        handler: handler,
                        onTogglePlay: _togglePlaybackWithPaywallGuard,
                      ),
                      const SizedBox(height: 18),
                      StreamBuilder<MediaItem?>(
                        stream: handler.mediaItem,
                        builder: (context, snapshot) {
                          final mediaItem = snapshot.data;
                          final downloadRequest = _buildDownloadRequest(
                            routeTrack: routeTrack,
                            mediaItem: mediaItem,
                          );
                          final offlineTrack = downloadRequest == null
                              ? null
                              : offlineState.byTrackId(downloadRequest.trackId);
                          return StreamBuilder<PlaybackState>(
                            stream: handler.playbackState,
                            builder: (context, playbackSnapshot) {
                              final appliedSpeed =
                                  playbackSnapshot.data?.speed ?? speed;
                              final isLoopEnabled =
                                  playbackSnapshot.data?.repeatMode ==
                                      AudioServiceRepeatMode.one;
                              return _SecondaryControls(
                                speedLabel: _formatSpeedLabel(appliedSpeed),
                                onSpeedTap: _toggleSpeed,
                                onLoopTap: () => _toggleSingleTrackLoop(
                                  isLoopEnabled: isLoopEnabled,
                                ),
                                isLoopEnabled: isLoopEnabled,
                                onDownloadTap: () => _handleDownloadTap(
                                  request: downloadRequest,
                                  currentTrack: offlineTrack,
                                ),
                                downloadStatus: offlineTrack?.status,
                                downloadProgress:
                                    offlineTrack?.downloadProgress,
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      _BottomActions(
                        onLyrics: () {
                          setState(() => _showLyrics = !_showLyrics);
                        },
                        isLyricsOpen: _showLyrics,
                      ),
                      const SizedBox(height: 18),
                      _InlineLyrics(visible: _showLyrics),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundLayers extends StatelessWidget {
  const _BackgroundLayers();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.backgroundTop,
                AppColors.backgroundMid,
                AppColors.backgroundBottom,
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.2,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                  stops: const [0.6, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final VoidCallback onSupportChat;
  final VoidCallback onLikeTap;
  final bool isLiked;
  final bool isLikeBusy;

  const _TopBar({
    required this.title,
    required this.onBack,
    required this.onSupportChat,
    required this.onLikeTap,
    required this.isLiked,
    required this.isLikeBusy,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_ios_new),
            color: AppColors.textPrimary,
          ),
          Expanded(
            child: Text(
              title,
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: onSupportChat,
                icon: const Icon(Icons.chat_bubble_outline),
                color: AppColors.textPrimary,
                iconSize: 20,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                tooltip: 'Customer support',
              ),
              IconButton(
                onPressed: isLikeBusy ? null : onLikeTap,
                icon: Icon(isLiked ? Icons.favorite : Icons.favorite_border),
                color: isLiked ? AppColors.glowGreen : AppColors.textPrimary,
                tooltip: isLiked ? 'Unlike song' : 'Like song',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArtworkCard extends StatelessWidget {
  final String? imageUrl;
  final List<String> imageUrls;
  final String defaultArtworkAsset;
  final bool showVideo;
  final VideoPlayerController? videoController;

  const _ArtworkCard({
    required this.imageUrl,
    required this.imageUrls,
    required this.defaultArtworkAsset,
    required this.showVideo,
    required this.videoController,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedImageUrls = resolveArtworkImageUrls(
      imageUrls: imageUrls,
      fallbackImageUrl: imageUrl,
    );
    final controller = videoController;
    final hasReadyVideo =
        showVideo && controller != null && controller.value.isInitialized;
    final showVideoSurface = showVideo;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.08),
                  Colors.white.withOpacity(0.03),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.45),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
            child: showVideoSurface
                ? (hasReadyVideo
                    ? Builder(
                        builder: (context) {
                          final videoAspectRatio =
                              controller.value.aspectRatio > 0
                                  ? controller.value.aspectRatio
                                  : (16 / 9);
                          return ColoredBox(
                            color: Colors.black,
                            child: ClipRect(
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: 100 * videoAspectRatio,
                                  height: 100,
                                  child: VideoPlayer(controller),
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: const [
                            ColoredBox(color: Colors.black),
                            Center(
                              child: SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ],
                        ))
                  : resolvedImageUrls.isEmpty
                      ? Image.asset(
                          defaultArtworkAsset,
                          fit: BoxFit.cover,
                        )
                      : _ArtworkNetworkImage(
                          imageUrls: resolvedImageUrls,
                          defaultArtworkAsset: defaultArtworkAsset,
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtworkNetworkImage extends StatefulWidget {
  final List<String> imageUrls;
  final String defaultArtworkAsset;

  const _ArtworkNetworkImage({
    required this.imageUrls,
    required this.defaultArtworkAsset,
  });

  @override
  State<_ArtworkNetworkImage> createState() => _ArtworkNetworkImageState();
}

class _ArtworkNetworkImageState extends State<_ArtworkNetworkImage> {
  int _index = 0;
  Timer? _slideTimer;

  @override
  void initState() {
    super.initState();
    _restartSlideTimer();
  }

  @override
  void didUpdateWidget(covariant _ArtworkNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrls != widget.imageUrls) {
      _index = 0;
      _restartSlideTimer();
    }
  }

  @override
  void dispose() {
    _slideTimer?.cancel();
    _slideTimer = null;
    super.dispose();
  }

  void _restartSlideTimer() {
    _slideTimer?.cancel();
    _slideTimer = null;
    if (widget.imageUrls.length <= 1) {
      return;
    }
    _slideTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || widget.imageUrls.length <= 1) {
        return;
      }
      setState(() {
        _index = (_index + 1) % widget.imageUrls.length;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.imageUrls.length) {
      return Image.asset(widget.defaultArtworkAsset, fit: BoxFit.cover);
    }
    return Image.network(
      widget.imageUrls[_index],
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) {
          return child;
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(widget.defaultArtworkAsset, fit: BoxFit.cover),
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ],
        );
      },
      errorBuilder: (_, __, ___) {
        debugPrint(
          '[PlayerArtwork] candidate failed: "${widget.imageUrls[_index]}" (index ${_index + 1}/${widget.imageUrls.length})',
        );
        if (_index < widget.imageUrls.length - 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() => _index += 1);
          });
          return Image.asset(widget.defaultArtworkAsset, fit: BoxFit.cover);
        }
        return Image.asset(widget.defaultArtworkAsset, fit: BoxFit.cover);
      },
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final AudioHandler handler;

  const _ProgressBar({required this.handler});

  Stream<Duration> get _positionStream => AudioService.position;

  Duration _safeInitialPosition() {
    try {
      return handler.playbackState.value.position;
    } catch (_) {
      return Duration.zero;
    }
  }

  MediaItem? _safeInitialMediaItem() {
    try {
      return handler.mediaItem.value;
    } catch (_) {
      return null;
    }
  }

  void _seekFromOffset({
    required double localDx,
    required double width,
    required Duration duration,
  }) {
    if (width <= 0 || duration <= Duration.zero) {
      return;
    }
    final ratio = (localDx / width).clamp(0.0, 1.0);
    final targetMs = (duration.inMilliseconds * ratio).round();
    handler.seek(Duration(milliseconds: targetMs));
  }

  @override
  Widget build(BuildContext context) {
    final initialPosition = _safeInitialPosition();
    final initialMediaItem = _safeInitialMediaItem();
    final initialDuration = initialMediaItem?.duration ?? Duration.zero;

    return Column(
      children: [
        StreamBuilder<MediaItem?>(
          stream: handler.mediaItem,
          initialData: initialMediaItem,
          builder: (context, mediaSnapshot) {
            final duration = mediaSnapshot.data?.duration ?? initialDuration;
            return StreamBuilder<Duration>(
              stream: _positionStream,
              initialData: initialPosition,
              builder: (context, positionSnapshot) {
                final position = positionSnapshot.data ?? initialPosition;
                final safePosition =
                    duration > Duration.zero && position > duration
                        ? duration
                        : position;
                final value = duration.inMilliseconds == 0
                    ? 0.0
                    : safePosition.inMilliseconds / duration.inMilliseconds;
                return LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        _seekFromOffset(
                          localDx: details.localPosition.dx,
                          width: constraints.maxWidth,
                          duration: duration,
                        );
                      },
                      onHorizontalDragStart: (details) {
                        _seekFromOffset(
                          localDx: details.localPosition.dx,
                          width: constraints.maxWidth,
                          duration: duration,
                        );
                      },
                      onHorizontalDragUpdate: (details) {
                        _seekFromOffset(
                          localDx: details.localPosition.dx,
                          width: constraints.maxWidth,
                          duration: duration,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: value.clamp(0.0, 1.0),
                            minHeight: 4,
                            backgroundColor: Colors.white.withOpacity(0.12),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.glowGreen),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
        const SizedBox(height: 8),
        StreamBuilder<MediaItem?>(
          stream: handler.mediaItem,
          initialData: initialMediaItem,
          builder: (context, mediaSnapshot) {
            final duration = mediaSnapshot.data?.duration ?? initialDuration;
            return StreamBuilder<Duration>(
              stream: _positionStream,
              initialData: initialPosition,
              builder: (context, positionSnapshot) {
                final position = positionSnapshot.data ?? initialPosition;
                final safePosition =
                    duration > Duration.zero && position > duration
                        ? duration
                        : position;
                String fmt(Duration d) =>
                    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(fmt(safePosition),
                        style: AppTextStyles.subtitle.copyWith(fontSize: 11)),
                    Text(fmt(duration),
                        style: AppTextStyles.subtitle.copyWith(fontSize: 11)),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _PrimaryControls extends StatelessWidget {
  final AudioHandler handler;
  final Future<void> Function() onTogglePlay;

  const _PrimaryControls({
    required this.handler,
    required this.onTogglePlay,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snapshot) {
        final playing = snapshot.data?.playing ?? false;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: () => handler.skipToPrevious(),
              icon: const Icon(Icons.skip_previous),
              color: AppColors.textPrimary,
              iconSize: 32,
            ),
            const SizedBox(width: 14),
            InkWell(
              onTap: () => unawaited(onTogglePlay()),
              borderRadius: BorderRadius.circular(40),
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.glowGreen,
                ),
                child: Icon(
                  playing ? Icons.pause : Icons.play_arrow,
                  color: Colors.black,
                  size: 32,
                ),
              ),
            ),
            const SizedBox(width: 14),
            IconButton(
              onPressed: () => handler.skipToNext(),
              icon: const Icon(Icons.skip_next),
              color: AppColors.textPrimary,
              iconSize: 32,
            ),
          ],
        );
      },
    );
  }
}

class _SecondaryControls extends StatelessWidget {
  final String speedLabel;
  final VoidCallback onSpeedTap;
  final VoidCallback onLoopTap;
  final bool isLoopEnabled;
  final VoidCallback onDownloadTap;
  final OfflineDownloadStatus? downloadStatus;
  final double? downloadProgress;

  const _SecondaryControls({
    required this.speedLabel,
    required this.onSpeedTap,
    required this.onLoopTap,
    required this.isLoopEnabled,
    required this.onDownloadTap,
    required this.downloadStatus,
    required this.downloadProgress,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _DownloadAction(
          status: downloadStatus,
          progress: downloadProgress,
          onTap: onDownloadTap,
        ),
        _SpeedChip(label: speedLabel, onTap: onSpeedTap),
        _SecondaryIcon(
          icon: Icons.repeat,
          onTap: onLoopTap,
          active: isLoopEnabled,
        ),
      ],
    );
  }
}

class _DownloadAction extends StatelessWidget {
  const _DownloadAction({
    required this.status,
    required this.progress,
    required this.onTap,
  });

  final OfflineDownloadStatus? status;
  final double? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;
    switch (status) {
      case OfflineDownloadStatus.completed:
        icon = Icons.download_done_rounded;
        color = AppColors.glowGreen;
        break;
      case OfflineDownloadStatus.failed:
        icon = Icons.error_outline;
        color = const Color(0xFFE78989);
        break;
      case OfflineDownloadStatus.downloading:
      case OfflineDownloadStatus.queued:
        icon = Icons.downloading_rounded;
        color = AppColors.glowGreen;
        break;
      case null:
        icon = Icons.download_outlined;
        color = AppColors.iconInactive.withOpacity(0.95);
        break;
    }

    final value = (progress ?? 0.0).clamp(0.0, 1.0);
    final showProgress = status == OfflineDownloadStatus.downloading ||
        status == OfflineDownloadStatus.queued;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          width: 26,
          height: 26,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (showProgress)
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    value: value <= 0 ? null : value,
                    strokeWidth: 2,
                    backgroundColor: Colors.white.withOpacity(0.1),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.glowGreen,
                    ),
                  ),
                ),
              Icon(icon, color: color, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  const _SecondaryIcon({
    required this.icon,
    this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        active ? AppColors.glowGreen : AppColors.iconInactive.withOpacity(0.9);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, color: color),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SpeedChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.04),
          border: Border.all(
            color: AppColors.textSecondary.withOpacity(0.25),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.subtitle.copyWith(
            fontSize: 12,
            color: AppColors.textPrimary.withOpacity(0.9),
          ),
        ),
      ),
    );
  }
}

class _BottomActions extends StatelessWidget {
  final VoidCallback onLyrics;
  final bool isLyricsOpen;

  const _BottomActions({
    required this.onLyrics,
    required this.isLyricsOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _BottomItem(label: 'Devices', icon: Icons.speaker),
        const SizedBox(width: 32),
        _BottomItem(
          label: 'Lyrics',
          icon: Icons.lyrics_outlined,
          active: isLyricsOpen,
          onTap: onLyrics,
        ),
      ],
    );
  }
}

class _BottomItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback? onTap;

  const _BottomItem({
    required this.label,
    required this.icon,
    this.active = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        active ? AppColors.glowGreen : AppColors.textSecondary.withOpacity(0.8);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 6),
            Text(
              label,
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 11,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineLyrics extends StatelessWidget {
  final bool visible;

  const _InlineLyrics({required this.visible});

  @override
  Widget build(BuildContext context) {
    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 240),
      crossFadeState:
          visible ? CrossFadeState.showFirst : CrossFadeState.showSecond,
      firstChild: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.white.withOpacity(0.03),
          border: Border.all(
            color: Colors.white.withOpacity(0.06),
          ),
        ),
        child: Column(
          children: [
            Text(
              'Lyrics',
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 12,
                color: AppColors.textSecondary.withOpacity(0.9),
              ),
            ),
            const SizedBox(height: 14),
            _LyricLine(
              text: 'Breathe in the quiet, let the night unfold',
              state: _LyricState.past,
            ),
            _LyricLine(
              text: 'Signals in the distance, stories yet untold',
              state: _LyricState.past,
            ),
            _LyricLine(
              text: 'We drift through silence, finding our way',
              state: _LyricState.active,
            ),
            _LyricLine(
              text: 'Hidden frequencies, guiding the day',
              state: _LyricState.upcoming,
            ),
            _LyricLine(
              text: 'Hold onto moments, soft and slow',
              state: _LyricState.upcoming,
            ),
            _LyricLine(
              text: 'Let the rhythm carry what we know',
              state: _LyricState.upcoming,
            ),
            const SizedBox(height: 8),
            Text(
              'Lyrics not available for some tracks',
              style: AppTextStyles.subtitle.copyWith(fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      secondChild: const SizedBox.shrink(),
    );
  }
}

enum _LyricState { past, active, upcoming }

class _LyricLine extends StatelessWidget {
  final String text;
  final _LyricState state;

  const _LyricLine({required this.text, required this.state});

  @override
  Widget build(BuildContext context) {
    Color color;
    FontWeight weight;
    double size;

    switch (state) {
      case _LyricState.active:
        color = AppColors.textPrimary;
        weight = FontWeight.w600;
        size = 16;
        break;
      case _LyricState.upcoming:
        color = AppColors.textSecondary.withOpacity(0.8);
        weight = FontWeight.w400;
        size = 15;
        break;
      case _LyricState.past:
        color = AppColors.textSecondary.withOpacity(0.5);
        weight = FontWeight.w400;
        size = 14;
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTextStyles.brandTitle.copyWith(
          fontSize: size,
          fontWeight: weight,
          color: color,
        ),
      ),
    );
  }
}
