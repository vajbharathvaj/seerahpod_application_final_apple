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
import '../data/library_models.dart';
import 'library_providers.dart';

class PlaylistsScreen extends ConsumerStatefulWidget {
  const PlaylistsScreen({super.key});

  @override
  ConsumerState<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends ConsumerState<PlaylistsScreen> {
  static const int _pageSize = 30;
  static const double _loadThreshold = 300;
  static const Duration _searchDebounceDuration = Duration(milliseconds: 300);
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _hasMore = false;
  int _nextOffset = 0;
  int _totalCount = 0;
  int _requestSerial = 0;
  bool _hasSearchText = false;
  String _searchQuery = '';
  List<LibraryPlaylist> _items = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(reset: true);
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
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining = _scroll.position.maxScrollExtent - _scroll.offset;
    if (remaining <= _loadThreshold) _load(reset: false);
  }

  void _onSearchChanged(String raw) {
    final normalized = raw.trim();
    if (_hasSearchText != normalized.isNotEmpty) {
      setState(() => _hasSearchText = normalized.isNotEmpty);
    }
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchDebounceDuration, () {
      if (!mounted || normalized == _searchQuery) {
        return;
      }
      setState(() {
        _searchQuery = normalized;
      });
      _load(reset: true);
    });
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _items = const [];
        _hasMore = false;
        _nextOffset = 0;
        _totalCount = 0;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    final accessToken = ref.read(authControllerProvider).accessToken;
    final offset = reset ? 0 : _nextOffset;
    final query = _searchQuery;
    final requestSerial = ++_requestSerial;
    try {
      final page = await ref.read(libraryApiProvider).getPlaylistsPage(
            accessToken: accessToken,
            limit: _pageSize,
            offset: offset,
            query: query,
          );
      if (!mounted || requestSerial != _requestSerial) return;
      final merged = reset ? page.items : [..._items, ...page.items];
      final seen = <String>{};
      final deduped =
          merged.where((e) => seen.add(e.id)).toList(growable: false);
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = null;
        _items = deduped;
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset ?? deduped.length;
      });
    } catch (e) {
      await _handlePaywallError(e);
      if (!mounted || requestSerial != _requestSerial) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = '$e';
      });
    }
  }

  void _openPlaylist(LibraryPlaylist playlist) {
    final accessToken = ref.read(authControllerProvider).accessToken;
    unawaited(
      ref.read(libraryApiProvider).trackPlaylistClick(
            playlistId: playlist.id,
            accessToken: accessToken,
            source: 'library',
            devicePlatform: 'android',
          ),
    );
    context.push(
      AppRoutes.libraryPlaylistById(id: playlist.id, name: playlist.title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSearch = _hasSearchText;
    return _LibraryBase(
      title: 'Playlists ($_totalCount)',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search playlists',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: hasSearch
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const _Loader()
                : _error != null
                    ? _Error(
                        message: _error!, onRetry: () => _load(reset: true))
                    : _items.isEmpty
                        ? _Empty(
                            message: hasSearch
                                ? 'No playlists found for "$_searchQuery".'
                                : 'No playlists found.',
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                            itemCount: _items.length + (_loadingMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index >= _items.length) {
                                return const _SmallLoader();
                              }
                              final p = _items[index];
                              final trackLabel =
                                  '${p.trackCount} ${p.trackCount == 1 ? "track" : "tracks"}';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: InkWell(
                                  onTap: () => _openPlaylist(p),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: Colors.white.withOpacity(0.04),
                                    ),
                                    child: Row(
                                      children: [
                                        _PlaylistThumb(playlist: p),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                p.title,
                                                style: AppTextStyles.brandTitle
                                                    .copyWith(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                trackLabel,
                                                style: AppTextStyles.subtitle
                                                    .copyWith(fontSize: 11),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class PodcastsScreen extends StatelessWidget {
  const PodcastsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _TracksScreen(title: 'Podcasts', podcasts: true);
}

class SongsScreen extends StatelessWidget {
  const SongsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _TracksScreen(title: 'All tracks', podcasts: false);
}

class _TracksScreen extends ConsumerStatefulWidget {
  final String title;
  final bool podcasts;

  const _TracksScreen({required this.title, required this.podcasts});

  @override
  ConsumerState<_TracksScreen> createState() => _TracksScreenState();
}

class _TracksScreenState extends ConsumerState<_TracksScreen> {
  static const int _pageSize = 35;
  static const double _loadThreshold = 300;
  final ScrollController _scroll = ScrollController();

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _hasMore = false;
  int _nextOffset = 0;
  int _totalCount = 0;
  String? _pendingTrackId;
  List<LibraryTrackItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load(reset: true);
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
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining = _scroll.position.maxScrollExtent - _scroll.offset;
    if (remaining <= _loadThreshold) _load(reset: false);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _items = const [];
        _hasMore = false;
        _nextOffset = 0;
        _totalCount = 0;
        _pendingTrackId = null;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    final accessToken = ref.read(authControllerProvider).accessToken;
    final offset = reset ? 0 : _nextOffset;
    try {
      final page = widget.podcasts
          ? await ref.read(libraryApiProvider).getPodcastTracksPage(
                accessToken: accessToken,
                limit: _pageSize,
                offset: offset,
              )
          : await ref.read(libraryApiProvider).getSongsTracksPage(
                accessToken: accessToken,
                limit: _pageSize,
                offset: offset,
              );
      if (!mounted) return;
      final merged = reset ? page.items : [..._items, ...page.items];
      final seen = <String>{};
      final deduped =
          merged.where((e) => seen.add(e.id)).toList(growable: false);
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = null;
        _items = deduped;
        _totalCount = page.totalCount;
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset ?? deduped.length;
      });
    } catch (e) {
      await _handlePaywallError(e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = '$e';
      });
    }
  }

  int _activeIndex({
    required MediaItem? current,
    required PlaybackState? state,
  }) {
    final currentTrackId = (current?.extras?['trackId'] ?? '').toString();
    final mediaMatch = _items.indexWhere((row) => row.id == currentTrackId);
    final processing = state?.processingState ?? AudioProcessingState.idle;
    final pending = _pendingTrackId == null
        ? -1
        : _items.indexWhere((row) => row.id == _pendingTrackId);
    if ((processing == AudioProcessingState.loading ||
            processing == AudioProcessingState.buffering) &&
        pending >= 0) {
      return pending;
    }
    if (mediaMatch >= 0) return mediaMatch;
    if (pending >= 0) return pending;
    return -1;
  }

  List<Map<String, dynamic>> _queuePayload() {
    final source = widget.podcasts ? 'search' : 'home';
    return _items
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
            'source': source,
          },
        )
        .toList(growable: false);
  }

  Future<void> _playInline(int index) async {
    if (index < 0 || index >= _items.length) return;
    final selected = _items[index];
    final handler = ref.read(audioHandlerProvider);
    PlaybackState? playback;
    MediaItem? media;
    try {
      playback = handler.playbackState.value;
    } catch (_) {
      playback = null;
    }
    try {
      media = handler.mediaItem.value;
    } catch (_) {
      media = null;
    }
    final active = _activeIndex(current: media, state: playback);
    if (active == index) {
      if (_pendingTrackId != null) setState(() => _pendingTrackId = null);
      if (playback?.playing == true) {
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

    final source = widget.podcasts ? 'search' : 'home';
    final accessToken = ref.read(authControllerProvider).accessToken;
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
          'source': source,
          'accessToken': accessToken,
          'queue': _queuePayload(),
          'queueIndex': index,
        },
      );
      await handler.play();
    } catch (_) {}
  }

  void _openPlayer(int index) {
    if (index < 0 || index >= _items.length) return;
    unawaited(_openPlayerWithPaywallCheck(index));
  }

  Future<void> _openPlayerWithPaywallCheck(int index) async {
    if (index < 0 || index >= _items.length || !mounted) return;
    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked || !mounted) {
      return;
    }

    final source = widget.podcasts ? 'search' : 'home';
    final selected = _items[index];
    final queue = _items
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
            source: source,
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
        source: source,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showAdvertisement = ref
        .watch(displayAdvertisementEnabledProvider)
        .maybeWhen(data: (value) => value, orElse: () => false);
    return _LibraryBase(
      title: '${widget.title} ($_totalCount)',
      child: _loading
          ? const _Loader()
          : _error != null
              ? _Error(message: _error!, onRetry: () => _load(reset: true))
              : _items.isEmpty
                  ? _Empty(
                      message: widget.podcasts
                          ? 'No podcast tracks found.'
                          : 'No tracks found.',
                    )
                  : StreamBuilder<MediaItem?>(
                      stream: ref.watch(audioHandlerProvider).mediaItem,
                      builder: (context, mediaSnap) {
                        return StreamBuilder<PlaybackState>(
                          stream: ref.watch(audioHandlerProvider).playbackState,
                          builder: (context, stateSnap) {
                            final state = stateSnap.data;
                            final isLoadingState = state?.processingState ==
                                    AudioProcessingState.loading ||
                                state?.processingState ==
                                    AudioProcessingState.buffering;
                            final active = _activeIndex(
                              current: mediaSnap.data,
                              state: state,
                            );
                            if (_pendingTrackId != null &&
                                !isLoadingState &&
                                active >= 0 &&
                                _items[active].id == _pendingTrackId) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                setState(() => _pendingTrackId = null);
                              });
                            }
                            return ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                              itemCount: _items.length + (_loadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= _items.length) {
                                  return const _SmallLoader();
                                }
                                final row = _items[index];
                                final rowActive = active == index;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _TrackTile(
                                    item: row,
                                    isPlaying:
                                        rowActive && (state?.playing ?? false),
                                    isLoading: rowActive && isLoadingState,
                                    showAdvertisement: showAdvertisement,
                                    onPlay: () => _playInline(index),
                                    onOpen: () => _openPlayer(index),
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    ),
    );
  }
}

class ArtistsScreen extends StatelessWidget {
  const ArtistsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _LibraryBase(title: 'Artists', child: _Empty(message: 'Disabled.'));
}

class AlbumsScreen extends StatelessWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _LibraryBase(title: 'Albums', child: _Empty(message: 'Disabled.'));
}

class _LibraryBase extends StatelessWidget {
  final String title;
  final Widget child;

  const _LibraryBase({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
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
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 16, 6),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          style: AppTextStyles.brandTitle.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  final LibraryTrackItem item;
  final bool isPlaying;
  final bool isLoading;
  final bool showAdvertisement;
  final VoidCallback onPlay;
  final VoidCallback onOpen;

  const _TrackTile({
    required this.item,
    required this.isPlaying,
    required this.isLoading,
    required this.showAdvertisement,
    required this.onPlay,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final images = resolveArtworkImageUrls(
      imageUrls: item.coverImageUrls,
      fallbackImageUrl: item.coverImageUrl,
    );
    final videoUrl = resolveMediaUrl(item.videoUrl);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.04),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(10),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.white.withOpacity(0.06),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _TrackTileArtwork(
                        videoUrl: videoUrl,
                        imageUrls: images,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: AppTextStyles.brandTitle.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.author,
                          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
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
          IconButton(
            onPressed: onPlay,
            icon: isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.glowGreen.withOpacity(0.9),
                    ),
                  )
                : Icon(
                    isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_fill,
                    color: AppColors.glowGreen.withOpacity(0.9),
                    size: 28,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TrackTileArtwork extends StatelessWidget {
  final String? videoUrl;
  final List<String> imageUrls;

  const _TrackTileArtwork({
    required this.videoUrl,
    required this.imageUrls,
  });

  @override
  Widget build(BuildContext context) {
    final videoCandidates = resolveMediaUrlCandidates(videoUrl);
    if (videoCandidates.isNotEmpty) {
      return _TrackTileLoopingVideo(
        videoUrls: videoCandidates,
        imageUrls: imageUrls,
      );
    }
    if (imageUrls.isNotEmpty) {
      return _TrackTileImage(imageUrls: imageUrls);
    }
    return const Icon(Icons.music_note, color: AppColors.iconInactive);
  }
}

class _TrackTileImage extends StatefulWidget {
  final List<String> imageUrls;

  const _TrackTileImage({required this.imageUrls});

  @override
  State<_TrackTileImage> createState() => _TrackTileImageState();
}

class _TrackTileImageState extends State<_TrackTileImage> {
  int _index = 0;
  Timer? _slideTimer;

  @override
  void initState() {
    super.initState();
    _restartSlideTimer();
  }

  @override
  void didUpdateWidget(covariant _TrackTileImage oldWidget) {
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
      return const Icon(Icons.music_note, color: AppColors.iconInactive);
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

class _TrackTileLoopingVideo extends StatefulWidget {
  final List<String> videoUrls;
  final List<String> imageUrls;

  const _TrackTileLoopingVideo({
    required this.videoUrls,
    required this.imageUrls,
  });

  @override
  State<_TrackTileLoopingVideo> createState() => _TrackTileLoopingVideoState();
}

class _TrackTileLoopingVideoState extends State<_TrackTileLoopingVideo> {
  VideoPlayerController? _controller;
  bool _videoFailed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeVideo());
  }

  @override
  void didUpdateWidget(covariant _TrackTileLoopingVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrls != widget.videoUrls) {
      unawaited(_initializeVideo());
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  Future<void> _initializeVideo() async {
    final currentGeneration = ++_generation;
    final previous = _controller;
    _controller = null;
    if (previous != null) {
      await previous.dispose();
    }
    if (!mounted || currentGeneration != _generation) {
      return;
    }
    setState(() {
      _videoFailed = false;
    });

    for (final candidate in widget.videoUrls) {
      final uri = Uri.tryParse(candidate);
      if (uri == null || !uri.hasScheme) {
        continue;
      }
      final controller = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: true,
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
          _controller = controller;
          _videoFailed = false;
        });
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
      _controller = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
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

    if (_videoFailed) {
      if (widget.imageUrls.isNotEmpty) {
        return _TrackTileImage(imageUrls: widget.imageUrls);
      }
      return const Icon(Icons.music_note, color: AppColors.iconInactive);
    }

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
}

class _PlaylistThumb extends StatelessWidget {
  final LibraryPlaylist playlist;

  const _PlaylistThumb({required this.playlist});

  @override
  Widget build(BuildContext context) {
    final images = <String>[
      ...playlist.previewCoverImageUrls,
      if ((playlist.coverImageUrl ?? '').trim().isNotEmpty)
        playlist.coverImageUrl!,
    ];
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.white.withOpacity(0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: images.isEmpty
            ? const Icon(Icons.queue_music, color: AppColors.iconInactive)
            : Image.network(resolveMediaUrl(images.first) ?? images.first,
                fit: BoxFit.cover),
      ),
    );
  }
}

class _Loader extends StatelessWidget {
  const _Loader();
  @override
  Widget build(BuildContext context) => const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
}

class _SmallLoader extends StatelessWidget {
  const _SmallLoader();
  @override
  Widget build(BuildContext context) => const Padding(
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

class _Empty extends StatelessWidget {
  final String message;
  const _Empty({required this.message});
  @override
  Widget build(BuildContext context) => Center(
        child: Text(
          message,
          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          textAlign: TextAlign.center,
        ),
      );
}

class _Error extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _Error({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}

