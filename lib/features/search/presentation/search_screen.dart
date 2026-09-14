import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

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

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;

  String _query = '';
  bool _isLoading = false;
  String? _error;
  List<SearchTrack> _results = const [];
  int _requestVersion = 0;

  bool _categoriesLoading = true;
  String? _categoriesError;
  List<SearchCategory> _browseCategories = const [];
  bool _suggestionsLoading = true;
  String? _suggestionsError;
  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _loadBrowseCategories();
    _loadSuggestedSearches();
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

  Future<void> _loadBrowseCategories() async {
    setState(() {
      _categoriesLoading = true;
      _categoriesError = null;
    });

    try {
      final accessToken = ref.read(authControllerProvider).accessToken;
      final categories = await ref.read(searchApiProvider).getBrowseCategories(
            accessToken: accessToken,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _categoriesLoading = false;
        _categoriesError = null;
        _browseCategories = categories;
      });
    } catch (err) {
      await _handlePaywallError(err);
      if (!mounted) {
        return;
      }
      setState(() {
        _categoriesLoading = false;
        _categoriesError = err.toString();
        _browseCategories = const [];
      });
    }
  }

  Future<void> _loadSuggestedSearches() async {
    setState(() {
      _suggestionsLoading = true;
      _suggestionsError = null;
    });

    try {
      final accessToken = ref.read(authControllerProvider).accessToken;
      final suggestions =
          await ref.read(searchApiProvider).getSuggestedSearches(
                accessToken: accessToken,
                minCount: 100,
                limit: 12,
              );
      if (!mounted) {
        return;
      }
      setState(() {
        _suggestionsLoading = false;
        _suggestionsError = null;
        _suggestions =
            suggestions.map((row) => row.query).toList(growable: false);
      });
    } catch (err) {
      await _handlePaywallError(err);
      if (!mounted) {
        return;
      }
      setState(() {
        _suggestionsLoading = false;
        _suggestionsError = err.toString();
        _suggestions = const [];
      });
    }
  }

  void _handleQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();

    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = null;
        _results = const [];
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () {
      _search(trimmed);
    });
  }

  Future<void> _search(String query) async {
    final requestId = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final accessToken = ref.read(authControllerProvider).accessToken;
      final results = await ref.read(searchApiProvider).searchTracks(
            query: query,
            accessToken: accessToken,
            limit: 24,
          );
      if (!mounted || requestId != _requestVersion) {
        return;
      }
      setState(() {
        _isLoading = false;
        _error = null;
        _results = results;
      });
    } catch (err) {
      await _handlePaywallError(err);
      if (!mounted || requestId != _requestVersion) {
        return;
      }
      setState(() {
        _isLoading = false;
        _error = err.toString();
        _results = const [];
      });
    }
  }

  void _applySuggestion(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _handleQueryChanged(value);
  }

  void _openCategory(SearchCategory category) {
    context.push(
      AppRoutes.searchCategoryById(id: category.id, name: category.name),
    );
  }

  void _playResult(int index) {
    if (index < 0 || index >= _results.length) {
      return;
    }
    unawaited(_playResultWithPaywallCheck(index));
  }

  Future<void> _playResultWithPaywallCheck(int index) async {
    if (index < 0 || index >= _results.length || !mounted) {
      return;
    }
    final blocked = await blockPlaybackIfLocked(context, ref);
    if (blocked || !mounted) {
      return;
    }

    final selected = _results[index];
    final queue = _results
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

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = _query.trim().isNotEmpty;
    final showAdvertisement = ref
        .watch(displayAdvertisementEnabledProvider)
        .maybeWhen(data: (value) => value, orElse: () => false);

    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new),
                        onPressed: () async {
                          await Navigator.of(context).maybePop();
                        },
                      ),
                      Expanded(
                        child: _SearchField(
                          controller: _controller,
                          focusNode: _focusNode,
                          onChanged: _handleQueryChanged,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: isSearching
                        ? _ResultsList(
                            query: _query,
                            isLoading: _isLoading,
                            error: _error,
                            results: _results,
                            showAdvertisement: showAdvertisement,
                            onTapResult: _playResult,
                          )
                        : _BrowseContent(
                            categories: _browseCategories,
                            categoriesLoading: _categoriesLoading,
                            categoriesError: _categoriesError,
                            suggestionsLoading: _suggestionsLoading,
                            suggestionsError: _suggestionsError,
                            suggestions: _suggestions,
                            onSuggestionTap: _applySuggestion,
                            onCategoryTap: _openCategory,
                            onRetryCategories: _loadBrowseCategories,
                            onRetrySuggestions: _loadSuggestedSearches,
                          ),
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

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, child) {
        final focused = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: Colors.white.withOpacity(0.06),
            border: Border.all(
              color: focused
                  ? AppColors.glowGreen.withOpacity(0.55)
                  : Colors.white.withOpacity(0.08),
            ),
            boxShadow: [
              if (focused)
                BoxShadow(
                  color: AppColors.glowGreen.withOpacity(0.18),
                  blurRadius: 10,
                ),
            ],
          ),
          child: Row(
            children: [
              Icon(Icons.search, color: AppColors.textPrimary.withOpacity(0.9)),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  cursorColor: AppColors.glowGreen,
                  decoration: InputDecoration(
                    hintText: 'Search podcasts, episodes, or topics',
                    hintStyle: AppTextStyles.subtitle.copyWith(fontSize: 12),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BrowseContent extends StatelessWidget {
  final List<SearchCategory> categories;
  final bool categoriesLoading;
  final String? categoriesError;
  final bool suggestionsLoading;
  final String? suggestionsError;
  final List<String> suggestions;
  final ValueChanged<String> onSuggestionTap;
  final ValueChanged<SearchCategory> onCategoryTap;
  final VoidCallback onRetryCategories;
  final VoidCallback onRetrySuggestions;

  const _BrowseContent({
    required this.categories,
    required this.categoriesLoading,
    required this.categoriesError,
    required this.suggestionsLoading,
    required this.suggestionsError,
    required this.suggestions,
    required this.onSuggestionTap,
    required this.onCategoryTap,
    required this.onRetryCategories,
    required this.onRetrySuggestions,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('browse'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Text(
          'Browse',
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary.withOpacity(0.9),
          ),
        ),
        const SizedBox(height: 12),
        if (categoriesLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (categoriesError != null && categoriesError!.trim().isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Colors.white.withOpacity(0.04),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  categoriesError!,
                  style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: onRetryCategories,
                  child: const Text('Retry categories'),
                ),
              ],
            ),
          )
        else if (categories.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Colors.white.withOpacity(0.04),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            child: Text(
              'No categories available.',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          )
        else
          _CategoryGrid(
            items: categories,
            onCategoryTap: onCategoryTap,
          ),
        const SizedBox(height: 22),
        Text(
          'Suggested searches',
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary.withOpacity(0.9),
          ),
        ),
        const SizedBox(height: 12),
        if (suggestionsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (suggestionsError != null &&
            suggestionsError!.trim().isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Colors.white.withOpacity(0.04),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  suggestionsError!,
                  style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: onRetrySuggestions,
                  child: const Text('Retry suggestions'),
                ),
              ],
            ),
          )
        else if (suggestions.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Colors.white.withOpacity(0.04),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
              ),
            ),
            child: Text(
              'No suggested searches yet.',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: suggestions
                .map(
                  (item) => InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onSuggestionTap(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        color: Colors.white.withOpacity(0.04),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.08),
                        ),
                      ),
                      child: Text(
                        item,
                        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
      ],
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  final List<SearchCategory> items;
  final ValueChanged<SearchCategory> onCategoryTap;

  const _CategoryGrid({
    required this.items,
    required this.onCategoryTap,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.35,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _CategoryCard(
          title: item.name,
          trackCount: item.trackCount,
          index: index,
          onTap: () => onCategoryTap(item),
        );
      },
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final String title;
  final int trackCount;
  final int index;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.title,
    required this.trackCount,
    required this.index,
    required this.onTap,
  });

  static const _palette = [
    Color(0xFF0F2F26),
    Color(0xFF123035),
    Color(0xFF102A1E),
    Color(0xFF102B2B),
    Color(0xFF1B2B1F),
    Color(0xFF143322),
    Color(0xFF12301C),
    Color(0xFF1A2A24),
  ];

  @override
  Widget build(BuildContext context) {
    final base = _palette[index % _palette.length];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: base,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              base.withOpacity(0.95),
              base.withOpacity(0.7),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            Text(
              '$trackCount songs',
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 11,
                color: AppColors.textSecondary.withOpacity(0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsList extends StatelessWidget {
  final String query;
  final bool isLoading;
  final String? error;
  final List<SearchTrack> results;
  final bool showAdvertisement;
  final ValueChanged<int> onTapResult;

  const _ResultsList({
    required this.query,
    required this.isLoading,
    required this.error,
    required this.results,
    required this.showAdvertisement,
    required this.onTapResult,
  });

  @override
  Widget build(BuildContext context) {
    final showFullScreenLoader = isLoading && results.isEmpty;
    if (showFullScreenLoader) {
      return const Center(
        key: ValueKey('search-loading'),
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (error != null && error!.trim().isNotEmpty) {
      return Center(
        key: const ValueKey('search-error'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            error!,
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (results.isEmpty) {
      return Center(
        key: const ValueKey('search-empty'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No songs found',
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try another name for "$query"',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          ],
        ),
      );
    }

    final list = ListView.separated(
      key: ValueKey('results-$query'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      itemCount: results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _ResultRow(
          result: results[index],
          showAdvertisement: showAdvertisement,
          onTap: () => onTapResult(index),
        );
      },
    );

    if (!isLoading) {
      return list;
    }

    return Stack(
      key: ValueKey('search-loading-with-results-$query'),
      children: [
        list,
        Positioned(
          top: 2,
          right: 26,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.backgroundMid.withOpacity(0.85),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  final SearchTrack result;
  final bool showAdvertisement;
  final VoidCallback onTap;

  const _ResultRow({
    required this.result,
    required this.showAdvertisement,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final category = result.categoryName.isEmpty ? 'Song' : result.categoryName;
    final imageCandidates = resolveArtworkImageUrls(
      imageUrls: result.coverImageUrls,
      fallbackImageUrl: result.coverImageUrl,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.04),
        ),
        child: Row(
          children: [
            _ResultArtwork(
              videoUrl: result.videoUrl,
              imageUrls: imageCandidates,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.title,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$category - ${result.author}',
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
    );
  }
}

class _ResultArtwork extends StatelessWidget {
  final String? videoUrl;
  final List<String> imageUrls;

  const _ResultArtwork({
    required this.videoUrl,
    required this.imageUrls,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.white.withOpacity(0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: _ResultLoopingVideoOrImageArtwork(
          videoUrl: videoUrl,
          imageUrls: imageUrls,
        ),
      ),
    );
  }
}

class _ResultLoopingVideoOrImageArtwork extends StatelessWidget {
  final String? videoUrl;
  final List<String> imageUrls;

  const _ResultLoopingVideoOrImageArtwork({
    required this.videoUrl,
    required this.imageUrls,
  });

  @override
  Widget build(BuildContext context) {
    final videoCandidates = resolveMediaUrlCandidates(videoUrl);
    if (videoCandidates.isNotEmpty) {
      return _ResultLoopingNetworkVideo(
        videoUrls: videoCandidates,
        imageUrls: imageUrls,
      );
    }
    if (imageUrls.isNotEmpty) {
      return _ResultImageArtwork(imageUrls: imageUrls);
    }
    return const Icon(Icons.music_note, color: AppColors.iconInactive);
  }
}

class _ResultImageArtwork extends StatefulWidget {
  final List<String> imageUrls;

  const _ResultImageArtwork({required this.imageUrls});

  @override
  State<_ResultImageArtwork> createState() => _ResultImageArtworkState();
}

class _ResultImageArtworkState extends State<_ResultImageArtwork> {
  int _index = 0;
  Timer? _slideTimer;

  @override
  void initState() {
    super.initState();
    _restartSlideTimer();
  }

  @override
  void didUpdateWidget(covariant _ResultImageArtwork oldWidget) {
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

class _ResultLoopingNetworkVideo extends StatefulWidget {
  final List<String> videoUrls;
  final List<String> imageUrls;

  const _ResultLoopingNetworkVideo({
    required this.videoUrls,
    required this.imageUrls,
  });

  @override
  State<_ResultLoopingNetworkVideo> createState() =>
      _ResultLoopingNetworkVideoState();
}

class _ResultLoopingNetworkVideoState
    extends State<_ResultLoopingNetworkVideo> {
  VideoPlayerController? _controller;
  bool _videoFailed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeVideo());
  }

  @override
  void didUpdateWidget(covariant _ResultLoopingNetworkVideo oldWidget) {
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
        return _ResultImageArtwork(imageUrls: widget.imageUrls);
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
