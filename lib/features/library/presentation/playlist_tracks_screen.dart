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
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/media_url.dart';
import '../../../core/widgets/track_advertisement_notice.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../player/presentation/player_track_data.dart';
import '../data/library_models.dart';
import 'library_providers.dart';

class PlaylistTracksScreen extends ConsumerStatefulWidget {
  final String playlistId;
  final String? playlistName;

  const PlaylistTracksScreen({
    super.key,
    required this.playlistId,
    this.playlistName,
  });

  @override
  ConsumerState<PlaylistTracksScreen> createState() =>
      _PlaylistTracksScreenState();
}

class _PlaylistTracksScreenState extends ConsumerState<PlaylistTracksScreen> {
  String? _pendingTrackId;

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
    required LibraryPlaylistTrack track,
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
    required List<LibraryPlaylistTrack> tracks,
    required MediaItem? currentMediaItem,
    required PlaybackState? playbackState,
  }) {
    final mediaMatchIndex = tracks.indexWhere(
      (track) =>
          _isActiveTrack(track: track, currentMediaItem: currentMediaItem),
    );
    final processingState =
        playbackState?.processingState ?? AudioProcessingState.idle;
    final isTransitionState = processingState == AudioProcessingState.loading ||
        processingState == AudioProcessingState.buffering;
    final pendingIndex = _pendingTrackId == null
        ? -1
        : tracks.indexWhere((track) => track.id == _pendingTrackId);
    final pendingValid = pendingIndex >= 0;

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

  Future<void> _playTrackInline({
    required List<LibraryPlaylistTrack> tracks,
    required int index,
  }) async {
    if (index < 0 || index >= tracks.length) {
      return;
    }
    final selected = tracks[index];
    final handler = ref.read(audioHandlerProvider);
    final accessToken = ref.read(authControllerProvider).accessToken;
    final currentMediaItem = _safeCurrentMediaItem(handler);
    final currentPlaybackState = _safePlaybackState(handler);
    final activeIndex = _resolveActiveTrackIndex(
      tracks: tracks,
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
      }
      return;
    }

    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked) {
      return;
    }

    final queuePayload = tracks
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
            'source': 'playlist',
          },
        )
        .toList(growable: false);

    try {
      if (_pendingTrackId != selected.id) {
        setState(() => _pendingTrackId = selected.id);
      }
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
          'source': 'playlist',
          'accessToken': accessToken,
          'queue': queuePayload,
          'queueIndex': index,
        },
      );
      await handler.play();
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

  void _openPlayer({
    required List<LibraryPlaylistTrack> tracks,
    required int index,
  }) {
    if (index < 0 || index >= tracks.length) {
      return;
    }
    unawaited(_openPlayerWithPaywallCheck(tracks: tracks, index: index));
  }

  Future<void> _openPlayerWithPaywallCheck({
    required List<LibraryPlaylistTrack> tracks,
    required int index,
  }) async {
    if (index < 0 || index >= tracks.length || !mounted) {
      return;
    }
    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked || !mounted) {
      return;
    }

    final selected = tracks[index];
    final queue = tracks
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
            source: 'playlist',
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
        source: 'playlist',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showAdvertisement = ref
        .watch(displayAdvertisementEnabledProvider)
        .maybeWhen(data: (value) => value, orElse: () => false);
    final resultAsync = ref.watch(
      libraryPlaylistTracksProvider(widget.playlistId),
    );

    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: resultAsync.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (_, __) => Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Failed to load playlist tracks.',
                        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => ref.refresh(
                            libraryPlaylistTracksProvider(widget.playlistId)),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (result) {
                final tracks = result.tracks;
                final title = widget.playlistName?.trim().isNotEmpty == true
                    ? widget.playlistName!.trim()
                    : result.playlist.title;
                final countLabel = '${tracks.length} songs';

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
                            playbackState?.processingState ??
                                AudioProcessingState.idle;
                        final isLoadingState = processingState ==
                                AudioProcessingState.loading ||
                            processingState == AudioProcessingState.buffering;
                        final activeIndex = _resolveActiveTrackIndex(
                          tracks: tracks,
                          currentMediaItem: currentMediaItem,
                          playbackState: playbackState,
                        );
                        final activeTrackId =
                            (activeIndex != null && activeIndex < tracks.length)
                                ? tracks[activeIndex].id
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

                        return Column(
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style:
                                              AppTextStyles.brandTitle.copyWith(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          countLabel,
                                          style: AppTextStyles.subtitle
                                              .copyWith(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: tracks.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No playable songs in this playlist',
                                        style: AppTextStyles.subtitle
                                            .copyWith(fontSize: 12),
                                      ),
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          20, 8, 20, 28),
                                      itemCount: tracks.length,
                                      itemBuilder: (context, index) {
                                        final track = tracks[index];
                                        final isActive = activeIndex == index;
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: _PlaylistTrackRow(
                                            track: track,
                                            isPlaying: isActive && isPlaying,
                                            isLoading:
                                                isActive && isLoadingState,
                                            showAdvertisement:
                                                showAdvertisement,
                                            onOpenPlayer: () => _openPlayer(
                                              tracks: tracks,
                                              index: index,
                                            ),
                                            onPlayTap: () => _playTrackInline(
                                              tracks: tracks,
                                              index: index,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTrackRow extends StatelessWidget {
  final LibraryPlaylistTrack track;
  final bool isPlaying;
  final bool isLoading;
  final bool showAdvertisement;
  final VoidCallback onOpenPlayer;
  final VoidCallback onPlayTap;

  const _PlaylistTrackRow({
    required this.track,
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
    final imageUrls = resolveArtworkImageUrls(
      imageUrls: track.coverImageUrls,
      fallbackImageUrl: track.coverImageUrl,
    );
    final videoUrl = resolveMediaUrl(track.videoUrl);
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
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white.withOpacity(0.06),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: _PlaylistTrackArtwork(
                          videoUrl: videoUrl,
                          imageUrls: imageUrls,
                        ),
                      ),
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
                    color: AppColors.glowGreen.withOpacity(0.85),
                    size: 28,
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTrackArtwork extends StatefulWidget {
  final String? videoUrl;
  final List<String> imageUrls;

  const _PlaylistTrackArtwork({
    required this.videoUrl,
    required this.imageUrls,
  });

  @override
  State<_PlaylistTrackArtwork> createState() => _PlaylistTrackArtworkState();
}

class _PlaylistTrackArtworkState extends State<_PlaylistTrackArtwork> {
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
  void didUpdateWidget(covariant _PlaylistTrackArtwork oldWidget) {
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
    if (hasReadyVideo) {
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
    }

    if (_videoFailed && _index >= widget.imageUrls.length) {
      return const Icon(Icons.music_note, color: AppColors.iconInactive);
    }

    if (!_videoFailed) {
      return const Stack(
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
      );
    }

    return Image.network(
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
        return const Icon(Icons.music_note, color: AppColors.iconInactive);
      },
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
