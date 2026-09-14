import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/audio/audio_providers.dart';
import '../../../core/audio/seerah_audio_handler.dart';
import '../../../core/config/platform_config_api.dart';
import '../../../core/paywall/playback_gate.dart';
import '../../../core/paywall/paywall_utils.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/media_url.dart';
import '../../../core/widgets/track_advertisement_notice.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../profile/presentation/subscription_billing_providers.dart';
import '../../player/presentation/player_track_data.dart';
import '../data/search_models.dart';
import 'search_providers.dart';

class CategoryTracksScreen extends ConsumerStatefulWidget {
  final String categoryId;
  final String? categoryName;

  const CategoryTracksScreen({
    super.key,
    required this.categoryId,
    this.categoryName,
  });

  @override
  ConsumerState<CategoryTracksScreen> createState() =>
      _CategoryTracksScreenState();
}

class _CategoryTracksScreenState extends ConsumerState<CategoryTracksScreen> {
  static const int _pageSize = 50;
  static const double _loadMoreThresholdPx = 320;

  final ScrollController _scrollController = ScrollController();

  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  String _categoryName = '';
  int _totalCount = 0;
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _pendingTrackId;
  List<SearchTrack> _tracks = const [];

  void _logPlayedTrack({
    required String action,
    required SearchTrack track,
  }) {
    final category = _categoryName.isEmpty
        ? (widget.categoryName ?? 'unknown')
        : _categoryName;
    debugPrint(
      '[CategoryTracks] $action | category="$category" | trackId="${track.id}" | title="${track.title}" | author="${track.author}"',
    );
  }

  Future<void> _handlePaywallError(Object err) async {
    if (!mounted || !isPaywallRequiredError(err)) {
      return;
    }
    final billing = ref.read(subscriptionBillingControllerProvider);
    if (billing.hasActiveEntitlement) {
      unawaited(
        ref
            .read(subscriptionBillingControllerProvider.notifier)
            .refresh(showLoading: false),
      );
      return;
    }
    await showPaywallUpgradeDialog(
      context,
      message: paywallErrorMessage(err),
    );
  }

  @override
  void initState() {
    super.initState();
    _categoryName = widget.categoryName?.trim() ?? '';
    _scrollController.addListener(_onScroll);
    _loadCategoryTracks(reset: true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final remaining =
        _scrollController.position.maxScrollExtent - _scrollController.offset;
    if (remaining <= _loadMoreThresholdPx) {
      _loadCategoryTracks(reset: false);
    }
  }

  Future<void> _loadCategoryTracks({required bool reset}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _isLoadingMore = false;
        _error = null;
        _tracks = const [];
        _totalCount = 0;
        _hasMore = false;
        _nextOffset = 0;
        _pendingTrackId = null;
      });
    } else {
      if (_isLoading || _isLoadingMore || !_hasMore) {
        return;
      }
      setState(() {
        _isLoadingMore = true;
      });
    }

    final offset = reset ? 0 : _nextOffset;

    try {
      final accessToken = ref.read(authControllerProvider).accessToken;
      final result = await ref.read(searchApiProvider).getCategoryTracks(
            categoryId: widget.categoryId,
            accessToken: accessToken,
            limit: _pageSize,
            offset: offset,
          );
      if (!mounted) {
        return;
      }

      final merged = reset
          ? List<SearchTrack>.from(result.tracks)
          : _mergeTracks(_tracks, result.tracks);

      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _error = null;
        _categoryName = result.category.name;
        _tracks = merged;
        _totalCount = result.totalCount;
        _hasMore = result.hasMore;
        _nextOffset = result.nextOffset ?? merged.length;
      });

      unawaited(_syncQueueInBackground());
    } catch (err) {
      await _handlePaywallError(err);
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _error = err.toString();
        if (reset) {
          _tracks = const [];
          _totalCount = 0;
          _hasMore = false;
          _nextOffset = 0;
          _pendingTrackId = null;
        }
      });
    }
  }

  List<SearchTrack> _mergeTracks(
    List<SearchTrack> current,
    List<SearchTrack> incoming,
  ) {
    if (incoming.isEmpty) {
      return List<SearchTrack>.from(current);
    }

    final seen = current.map((e) => e.id).toSet();
    final merged = List<SearchTrack>.from(current);
    for (final track in incoming) {
      if (seen.add(track.id)) {
        merged.add(track);
      }
    }
    return merged;
  }

  void _openPlayer(int index) {
    if (index < 0 || index >= _tracks.length) {
      return;
    }
    unawaited(_openPlayerWithPaywallCheck(index));
  }

  Future<void> _openPlayerWithPaywallCheck(int index) async {
    if (index < 0 || index >= _tracks.length || !mounted) {
      return;
    }
    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked || !mounted) {
      return;
    }

    final selected = _tracks[index];
    final queue = _tracks
        .map(
          (row) => PlayerQueueItem(
            id: row.id,
            title: row.title,
            artist: row.author,
            coverImageUrl: row.coverImageUrl,
            coverImageUrls: row.coverImageUrls,
            audioUrl: row.audioUrl,
            videoUrl: row.videoUrl,
            durationSeconds: row.durationSeconds,
            source: 'search',
          ),
        )
        .toList(growable: false);

    context.push(
      AppRoutes.player,
      extra: PlayerTrackData(
        id: selected.id,
        title: selected.title,
        artist: selected.author,
        coverImageUrl: selected.coverImageUrl,
        coverImageUrls: selected.coverImageUrls,
        audioUrl: selected.audioUrl,
        videoUrl: selected.videoUrl,
        durationSeconds: selected.durationSeconds,
        queue: queue,
        queueIndex: index,
        source: 'search',
      ),
    );
  }

  MediaItem? _safeCurrentMediaItem(AudioHandler handler) {
    try {
      return handler.mediaItem.value;
    } catch (_) {
      return null;
    }
  }

  PlaybackState? _safePlaybackState(AudioHandler handler) {
    try {
      return handler.playbackState.value;
    } catch (_) {
      return null;
    }
  }

  bool _isActiveTrack({
    required SearchTrack track,
    required MediaItem? currentMediaItem,
  }) {
    if (currentMediaItem == null) {
      return false;
    }

    final activeId = currentMediaItem.id;
    final candidates = <String>[
      ...resolveMediaUrlCandidates(track.audioUrl),
      ...resolveMediaUrlCandidates(track.videoUrl),
    ];
    if (candidates.contains(activeId)) {
      return true;
    }

    final titleMatches = currentMediaItem.title.trim().toLowerCase() ==
        track.title.trim().toLowerCase();
    final artistMatches =
        (currentMediaItem.artist ?? '').trim().toLowerCase() ==
            track.author.trim().toLowerCase();
    return titleMatches && artistMatches;
  }

  int? _resolveActiveTrackIndex({
    required MediaItem? currentMediaItem,
    required PlaybackState? playbackState,
  }) {
    final mediaMatchIndex = _tracks.indexWhere((track) =>
        _isActiveTrack(track: track, currentMediaItem: currentMediaItem));
    final processingState =
        playbackState?.processingState ?? AudioProcessingState.idle;
    final isTransitionState = processingState == AudioProcessingState.loading ||
        processingState == AudioProcessingState.buffering;
    final pendingIndex = _pendingTrackId == null
        ? -1
        : _tracks.indexWhere((track) => track.id == _pendingTrackId);
    final pendingValid = pendingIndex >= 0;

    // During load/buffer, mediaItem may lag behind the tap; use local pending index.
    if (isTransitionState && pendingValid) {
      return pendingIndex;
    }
    if (mediaMatchIndex >= 0) {
      return mediaMatchIndex;
    }
    if (pendingValid) {
      return pendingIndex;
    }
    return null;
  }

  Future<void> _syncQueueInBackground() async {
    if (_tracks.isEmpty) {
      return;
    }

    final handler = ref.read(audioHandlerProvider);
    final currentMediaItem = _safeCurrentMediaItem(handler);
    final playbackState = _safePlaybackState(handler);
    final activeIndex = _resolveActiveTrackIndex(
      currentMediaItem: currentMediaItem,
      playbackState: playbackState,
    );
    if (activeIndex == null) {
      return;
    }

    final queuePayload = _tracks
        .map(
          (row) => <String, dynamic>{
            'trackId': row.id,
            'title': row.title,
            'artist': row.author,
            'audioUrl': resolveMediaUrl(row.audioUrl),
            'videoUrl': resolveMediaUrl(row.videoUrl),
            'coverImageUrl': resolveMediaUrl(row.coverImageUrl),
            'coverImageUrls': resolveMediaUrls(row.coverImageUrls),
            'durationSeconds': row.durationSeconds,
            'source': 'search',
          },
        )
        .toList(growable: false);
    final accessToken = ref.read(authControllerProvider).accessToken;

    try {
      await handler.customAction(
        SeerahAudioHandler.actionUpdateQueue,
        <String, dynamic>{
          'queue': queuePayload,
          'queueIndex': activeIndex,
          'accessToken': accessToken,
        },
      );
    } catch (_) {}
  }

  Future<void> _playTrackInline(int index) async {
    if (index < 0 || index >= _tracks.length) {
      return;
    }

    final selected = _tracks[index];
    final handler = ref.read(audioHandlerProvider);
    final accessToken = ref.read(authControllerProvider).accessToken;
    final currentMediaItem = _safeCurrentMediaItem(handler);
    final currentPlaybackState = _safePlaybackState(handler);
    final activeIndex = _resolveActiveTrackIndex(
      currentMediaItem: currentMediaItem,
      playbackState: currentPlaybackState,
    );
    final isSelectedActive = activeIndex == index;

    if (isSelectedActive) {
      if (_pendingTrackId != null) {
        setState(() => _pendingTrackId = null);
      }
      if (currentPlaybackState?.playing == true) {
        await handler.pause();
      } else {
        final blocked = await blockPlaybackIfLocked(context, ref);
        if (blocked) {
          return;
        }
        await handler.play();
        _logPlayedTrack(action: 'resume', track: selected);
      }
      return;
    }

    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked) {
      return;
    }

    try {
      if (_pendingTrackId != selected.id) {
        setState(() => _pendingTrackId = selected.id);
      }
      // Queue/queueIndex are sent up front (not left to the later
      // _syncQueueInBackground call) so Next/Previous have somewhere to go
      // immediately - without this, the handler starts with a queue of
      // just this one track, and tapping Next right after starting
      // playback does nothing until the background sync lands.
      final queuePayload = _tracks
          .map(
            (row) => <String, dynamic>{
              'trackId': row.id,
              'title': row.title,
              'artist': row.author,
              'audioUrl': resolveMediaUrl(row.audioUrl),
              'videoUrl': resolveMediaUrl(row.videoUrl),
              'coverImageUrl': resolveMediaUrl(row.coverImageUrl),
              'coverImageUrls': resolveMediaUrls(row.coverImageUrls),
              'durationSeconds': row.durationSeconds,
              'source': 'search',
            },
          )
          .toList(growable: false);
      await handler.customAction(
        SeerahAudioHandler.actionLoadTrack,
        <String, dynamic>{
          'trackId': selected.id,
          'title': selected.title,
          'artist': selected.author,
          'audioUrl': resolveMediaUrl(selected.audioUrl),
          'videoUrl': resolveMediaUrl(selected.videoUrl),
          'coverImageUrl': resolveMediaUrl(selected.coverImageUrl),
          'coverImageUrls': resolveMediaUrls(selected.coverImageUrls),
          'durationSeconds': selected.durationSeconds,
          'source': 'search',
          'accessToken': accessToken,
          'queue': queuePayload,
          'queueIndex': index,
        },
      );
      await handler.play();
      _logPlayedTrack(action: 'start', track: selected);
      unawaited(_syncQueueInBackground());
    } catch (_) {
      if (mounted && _pendingTrackId != null) {
        setState(() => _pendingTrackId = null);
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to play this track right now.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _categoryName.isEmpty
        ? (widget.categoryName ?? 'Category')
        : _categoryName;
    final songsLabelCount = _totalCount > 0 ? _totalCount : _tracks.length;

    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 16, 6),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new),
                        onPressed: () {
                          Navigator.of(context).maybePop();
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: AppTextStyles.brandTitle.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$songsLabelCount songs',
                              style:
                                  AppTextStyles.subtitle.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _buildContent(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final showAdvertisement = ref
        .watch(displayAdvertisementEnabledProvider)
        .maybeWhen(data: (value) => value, orElse: () => false);
    if (_isLoading) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_error != null && _error!.trim().isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextButton(
                onPressed: () => _loadCategoryTracks(reset: true),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_tracks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No songs in this category',
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try another category from browse',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          ],
        ),
      );
    }

    final handler = ref.watch(audioHandlerProvider);
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, mediaSnapshot) {
        final currentMediaItem = mediaSnapshot.data;
        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          builder: (context, stateSnapshot) {
            final playbackState = stateSnapshot.data;
            final isPlaying = playbackState?.playing ?? false;
            final processingState =
                playbackState?.processingState ?? AudioProcessingState.idle;
            final isLoadingState =
                processingState == AudioProcessingState.loading ||
                    processingState == AudioProcessingState.buffering;
            final activeIndex = _resolveActiveTrackIndex(
              currentMediaItem: currentMediaItem,
              playbackState: playbackState,
            );
            final activeTrackId = (activeIndex != null &&
                    activeIndex >= 0 &&
                    activeIndex < _tracks.length)
                ? _tracks[activeIndex].id
                : null;
            if (_pendingTrackId != null &&
                !isLoadingState &&
                activeTrackId == _pendingTrackId) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _pendingTrackId == null) {
                  return;
                }
                setState(() => _pendingTrackId = null);
              });
            }

            final itemCount = _tracks.length + (_isLoadingMore ? 1 : 0);

            return ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              itemCount: itemCount,
              itemBuilder: (context, index) {
                if (index >= _tracks.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }

                final track = _tracks[index];
                final isActive = activeIndex == index;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _TrackRow(
                    track: track,
                    isActive: isActive,
                    isPlaying: isActive && isPlaying,
                    isLoading: isActive && isLoadingState,
                    showAdvertisement: showAdvertisement,
                    onOpenPlayer: () => _openPlayer(index),
                    onPlayTap: () => _playTrackInline(index),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _TrackRow extends StatelessWidget {
  final SearchTrack track;
  final bool isActive;
  final bool isPlaying;
  final bool isLoading;
  final bool showAdvertisement;
  final VoidCallback onOpenPlayer;
  final VoidCallback onPlayTap;

  const _TrackRow({
    required this.track,
    required this.isActive,
    required this.isPlaying,
    required this.isLoading,
    required this.showAdvertisement,
    required this.onOpenPlayer,
    required this.onPlayTap,
  });

  String _durationLabel(int? seconds) {
    if (seconds == null || seconds <= 0) {
      return '';
    }
    final mins = seconds ~/ 60;
    final rem = seconds % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final imageCandidates = resolveArtworkImageUrls(
      imageUrls: track.coverImageUrls,
      fallbackImageUrl: track.coverImageUrl,
    );
    final duration = _durationLabel(track.durationSeconds);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.04),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpenPlayer,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    _TrackArtwork(
                      videoUrl: track.videoUrl,
                      imageUrls: imageCandidates,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            style: AppTextStyles.brandTitle.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            duration.isEmpty
                                ? track.author
                                : '${track.author} - $duration',
                            style:
                                AppTextStyles.subtitle.copyWith(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          TrackAdvertisementNotice(visible: showAdvertisement),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onPlayTap,
            icon: isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.1,
                      color: AppColors.glowGreen.withOpacity(0.9),
                    ),
                  )
                : Icon(
                    isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_fill,
                    color: isActive
                        ? AppColors.primaryGreen
                        : AppColors.glowGreen.withOpacity(0.85),
                    size: 28,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TrackArtwork extends StatefulWidget {
  final String? videoUrl;
  final List<String> imageUrls;

  const _TrackArtwork({
    required this.videoUrl,
    required this.imageUrls,
  });

  @override
  State<_TrackArtwork> createState() => _TrackArtworkState();
}

class _TrackArtworkState extends State<_TrackArtwork> {
  int _index = 0;
  VideoPlayerController? _videoController;
  bool _videoFailed = false;
  int _generation = 0;
  Timer? _slideTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeVideo());
  }

  @override
  void didUpdateWidget(covariant _TrackArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrls != widget.imageUrls) {
      _index = 0;
      _syncSlideTimer();
    }
    if (oldWidget.videoUrl != widget.videoUrl) {
      unawaited(_initializeVideo());
    }
  }

  @override
  void dispose() {
    _slideTimer?.cancel();
    _slideTimer = null;
    final controller = _videoController;
    _videoController = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  Future<void> _initializeVideo() async {
    final currentGeneration = ++_generation;
    final previous = _videoController;
    _videoController = null;
    if (previous != null) {
      await previous.dispose();
    }
    if (!mounted || currentGeneration != _generation) {
      return;
    }

    final videoCandidates = resolveMediaUrlCandidates(widget.videoUrl);
    if (videoCandidates.isEmpty) {
      setState(() {
        _videoFailed = true;
      });
      _syncSlideTimer();
      return;
    }

    setState(() {
      _videoFailed = false;
    });

    for (final candidate in videoCandidates) {
      final uri = Uri.tryParse(candidate);
      if (uri == null || !uri.hasScheme) {
        continue;
      }
      final controller = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: false,
        ),
      );
      try {
        await controller.initialize().timeout(const Duration(seconds: 6));
        if (!mounted || currentGeneration != _generation) {
          await controller.dispose();
          return;
        }
        await controller.setLooping(true);
        await controller.setVolume(0.0);
        await controller.play();
        setState(() {
          _videoController = controller;
          _videoFailed = false;
        });
        _syncSlideTimer();
        return;
      } catch (_) {
        await controller.dispose();
      }
    }

    if (!mounted || currentGeneration != _generation) {
      return;
    }
    setState(() {
      _videoFailed = true;
      _videoController = null;
    });
    _syncSlideTimer();
  }

  void _syncSlideTimer() {
    _slideTimer?.cancel();
    _slideTimer = null;
    if (!_videoFailed || widget.imageUrls.length <= 1) {
      return;
    }
    _slideTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || !_videoFailed || widget.imageUrls.length <= 1) {
        return;
      }
      setState(() {
        _index = (_index + 1) % widget.imageUrls.length;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _videoController;
    final hasReadyVideo = controller != null && controller.value.isInitialized;
    final hasImage = _index < widget.imageUrls.length;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.white.withOpacity(0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: hasReadyVideo
            ? Builder(
                builder: (context) {
                  final videoAspectRatio = controller.value.aspectRatio > 0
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
            : _videoFailed
                ? (!hasImage
                    ? const Icon(Icons.music_note,
                        color: AppColors.iconInactive)
                    : Image.network(
                        widget.imageUrls[_index],
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) {
                          if (_index < widget.imageUrls.length - 1) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) {
                                return;
                              }
                              setState(() => _index += 1);
                            });
                            return const SizedBox.shrink();
                          }
                          return const Icon(
                            Icons.music_note,
                            color: AppColors.iconInactive,
                          );
                        },
                      ))
                : const Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: Colors.black),
                      Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _BackgroundLayers extends StatelessWidget {
  const _BackgroundLayers();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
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
    );
  }
}
