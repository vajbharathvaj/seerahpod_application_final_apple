import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/platform_config_api.dart';
import '../../../core/paywall/playback_gate.dart';
import '../../../core/paywall/paywall_utils.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/track_advertisement_notice.dart';
import '../../../core/utils/media_url.dart';
import '../../../core/routing/app_routes.dart';
import '../data/home_models.dart';
import '../../player/presentation/player_track_data.dart';
import '../../profile/presentation/subscription_billing_providers.dart';
import 'home_providers.dart';

const String _defaultArtworkAsset = 'assets/images/notilogo.png';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _paywallPromptOpen = false;

  String _continueListeningErrorMessage(Object? err) {
    if (err != null && isPaywallRequiredError(err)) {
      return 'Upgrade to continue listening.';
    }
    final raw = (err ?? '').toString().toLowerCase();
    if (raw.contains('401') ||
        raw.contains('not authenticated') ||
        raw.contains('authentication credentials')) {
      return 'Upgrade to continue listening.';
    }
    return 'Failed to load continue listening.';
  }

  Future<void> _maybePromptPaywall(List<Object?> errors) async {
    if (!mounted || _paywallPromptOpen) {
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
    final match = errors.whereType<Object>().firstWhere(
          (err) => isPaywallRequiredError(err),
          orElse: () => const _NoPaywallError(),
        );
    if (match is _NoPaywallError) {
      return;
    }

    _paywallPromptOpen = true;
    final message = paywallErrorMessage(match);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _paywallPromptOpen = false;
        return;
      }
      await showPaywallUpgradeDialog(context, message: message);
      _paywallPromptOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final continueListening = ref.watch(continueListeningProvider);
    final recommendations = ref.watch(recommendationsProvider);
    final recent = ref.watch(recentlyPlayedProvider);
    final showAdvertisement = ref
        .watch(displayAdvertisementEnabledProvider)
        .maybeWhen(data: (value) => value, orElse: () => false);
    unawaited(
      _maybePromptPaywall([
        continueListening.asError?.error,
        recommendations.asError?.error,
        recent.asError?.error,
      ]),
    );

    return Scaffold(
      backgroundColor: AppColors.backgroundBottom,
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
              children: [
                _HeaderSection(),
                const SizedBox(height: 28),
                _SectionTitle(
                  title: 'Continue Listening',
                ),
                const SizedBox(height: 12),
                continueListening.when(
                  data: (items) => items.isEmpty
                      ? const _SectionStatus(
                          message: 'No continue listening tracks yet.',
                        )
                      : _ContinueListeningRow(
                          items: items.take(5).toList(growable: false),
                          showAdvertisement: showAdvertisement,
                        ),
                  loading: () => const _SectionStatus(
                    message: 'Loading continue listening...',
                  ),
                  error: (err, __) => _SectionStatus(
                    message: _continueListeningErrorMessage(err),
                  ),
                ),
                const SizedBox(height: 30),
                _SectionTitle(title: 'Recommended for You'),
                const SizedBox(height: 12),
                recommendations.when(
                  data: (sections) => sections.isEmpty
                      ? const _SectionStatus(message: 'No recommendations yet.')
                      : Column(
                          children: sections.map((section) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _SectionTitle(title: section.name),
                                  const SizedBox(height: 10),
                                  section.items.isEmpty
                                      ? const _SectionStatus(
                                          message: 'No tracks in this section.',
                                        )
                                      : _ArtworkRow(
                                          items: section.items,
                                          showAdvertisement: showAdvertisement,
                                        ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                  loading: () => const _SectionStatus(
                      message: 'Loading recommendations...'),
                  error: (_, __) => _SectionStatus(
                      message: 'Failed to load recommendations.'),
                ),
                const SizedBox(height: 30),
                _SectionTitle(title: 'Recently Played'),
                const SizedBox(height: 12),
                recent.when(
                  data: (items) => items.isEmpty
                      ? const _SectionStatus(
                          message: 'No recently played songs yet.',
                        )
                      : _RecentList(
                          items: items.take(5).toList(growable: false),
                          showAdvertisement: showAdvertisement,
                        ),
                  loading: () => const _SectionStatus(
                    message: 'Loading recently played...',
                  ),
                  error: (_, __) => const _SectionStatus(
                    message: 'Failed to load recently played songs.',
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

class _NoPaywallError {
  const _NoPaywallError();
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
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.backgroundTop,
                AppColors.backgroundMid,
                AppColors.backgroundBottom,
              ],
            ),
          ),
        ),
        Positioned(
          top: -180,
          left: -120,
          child: _Glow(
            color: AppColors.glowGreen.withOpacity(0.10),
            size: 300,
          ),
        ),
        Positioned(
          bottom: -200,
          right: -140,
          child: _Glow(
            color: AppColors.glowGreen.withOpacity(0.08),
            size: 360,
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.15,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.65),
                  ],
                  stops: const [0.55, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Text(
                    'Good evening',
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                      shadows: [
                        Shadow(
                          color: AppColors.primaryGreen.withOpacity(0.28),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    bottom: -2,
                    child: Container(
                      width: 82,
                      height: 3,
                      decoration: BoxDecoration(
                        color: AppColors.primaryGreen.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryGreen.withOpacity(0.4),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Seerah Pod Listener',
                style: AppTextStyles.subtitle.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            IconButton(
              onPressed: () => context.push(AppRoutes.search),
              icon: const Icon(Icons.search),
              color: AppColors.primaryGreen,
            ),
            InkWell(
              onTap: () => context.push(AppRoutes.profile),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.02),
                  border: Border.all(
                    color: AppColors.primaryGreen.withOpacity(0.65),
                  ),
                ),
                child: const Icon(
                  Icons.person_outline,
                  color: AppColors.primaryGreen,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final isContinueListening = title == 'Continue Listening';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            if (isContinueListening)
              Container(
                width: 4,
                height: 18,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryGreen.withOpacity(0.4),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            Text(
              title,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isContinueListening
                    ? AppColors.primaryGreen
                    : AppColors.textPrimary.withOpacity(0.88),
              ),
            ),
          ],
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: AppTextStyles.subtitle.copyWith(
              fontSize: 12,
              color: AppColors.primaryGreen.withOpacity(0.85),
            ),
          ),
      ],
    );
  }
}

class _ContinueListeningRow extends StatelessWidget {
  final List<ListeningItem> items;
  final bool showAdvertisement;

  const _ContinueListeningRow({
    required this.items,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context) {
    final queueItems = items
        .map(
          (item) => PlayerQueueItem(
            id: item.id,
            title: item.title,
            artist: item.author,
            coverImageUrl: item.coverImageUrl,
            coverImageUrls: item.coverImageUrls,
            audioUrl: item.audioUrl,
            videoUrl: item.videoUrl,
            durationSeconds: item.durationSeconds,
            source: 'home',
          ),
        )
        .toList(growable: false);
    return SizedBox(
      height: 170,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final item = items[index];
          return _ContinueListeningCard(
            item: item,
            queue: queueItems,
            queueIndex: index,
            showAdvertisement: showAdvertisement,
          );
        },
      ),
    );
  }
}

class _ContinueListeningCard extends ConsumerWidget {
  final ListeningItem item;
  final List<PlayerQueueItem> queue;
  final int queueIndex;
  final bool showAdvertisement;

  const _ContinueListeningCard({
    required this.item,
    required this.queue,
    required this.queueIndex,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      onTap: () async {
        final blocked = await blockPlaybackIfLocked(context, ref);
        if (blocked || !context.mounted) {
          return;
        }
        context.push(
          AppRoutes.player,
          extra: PlayerTrackData(
            id: item.id,
            title: item.title,
            artist: item.author,
            coverImageUrl: item.coverImageUrl,
            coverImageUrls: item.coverImageUrls,
            audioUrl: item.audioUrl,
            videoUrl: item.videoUrl,
            durationSeconds: item.durationSeconds,
            queue: queue,
            queueIndex: queueIndex,
            source: 'home',
            initialPositionSeconds: item.resumePositionSeconds,
          ),
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withOpacity(0.06),
              Colors.white.withOpacity(0.02),
            ],
          ),
          border: Border.all(
            color: AppColors.primaryGreen.withOpacity(0.35),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: AppColors.primaryGreen.withOpacity(0.18),
              blurRadius: 20,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ContinueArtwork(
              imageUrl: item.coverImageUrl,
              imageUrls: item.coverImageUrls,
              videoUrl: item.videoUrl,
              label: item.artworkLabel,
            ),
            const SizedBox(height: 14),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.author,
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
            TrackAdvertisementNotice(visible: showAdvertisement),
            const Spacer(),
            _GreenProgressBar(value: item.progress),
          ],
        ),
      ),
    );
  }
}

class _ContinueArtwork extends StatelessWidget {
  final String? imageUrl;
  final List<String> imageUrls;
  final String? videoUrl;
  final String label;

  const _ContinueArtwork({
    required this.imageUrl,
    required this.imageUrls,
    required this.videoUrl,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final imageCandidates = resolveArtworkImageUrls(
      imageUrls: imageUrls,
      fallbackImageUrl: imageUrl,
    );
    return SizedBox(
      width: 56,
      height: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: _LoopingVideoOrImageArtwork(
          videoUrl: videoUrl,
          imageUrls: imageCandidates,
          fallback: _ArtworkBadge(label: label, size: 56),
        ),
      ),
    );
  }
}

class _ArtworkRow extends StatelessWidget {
  final List<dynamic> items;
  final bool showAdvertisement;

  const _ArtworkRow({
    required this.items,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context) {
    final queueItems = items
        .map(
          (item) => PlayerQueueItem(
            id: item.id,
            title: item.title,
            artist: item.author,
            coverImageUrl: item.coverImageUrl,
            coverImageUrls: item.coverImageUrls,
            audioUrl: item.audioUrl,
            videoUrl: item.videoUrl,
            durationSeconds: item.durationSeconds,
            source: 'recommended',
          ),
        )
        .toList(growable: false);
    return SizedBox(
      height: 232,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final item = items[index];
          return _ArtworkCard(
            id: item.id,
            title: item.title,
            author: item.author,
            coverImageUrl: item.coverImageUrl,
            coverImageUrls: item.coverImageUrls,
            audioUrl: item.audioUrl,
            videoUrl: item.videoUrl,
            durationSeconds: item.durationSeconds,
            queue: queueItems,
            queueIndex: index,
            width: 160,
            showAdvertisement: showAdvertisement,
          );
        },
      ),
    );
  }
}

class _SectionStatus extends StatelessWidget {
  final String message;

  const _SectionStatus({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(
          color: Colors.white.withOpacity(0.08),
        ),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        message,
        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
      ),
    );
  }
}

class _ArtworkCard extends ConsumerWidget {
  final String id;
  final String title;
  final String author;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final List<PlayerQueueItem> queue;
  final int queueIndex;
  final double width;
  final bool showAdvertisement;

  const _ArtworkCard({
    required this.id,
    required this.title,
    required this.author,
    required this.coverImageUrl,
    required this.coverImageUrls,
    required this.audioUrl,
    required this.videoUrl,
    required this.durationSeconds,
    required this.queue,
    required this.queueIndex,
    required this.width,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coverCandidates = resolveArtworkImageUrls(
      imageUrls: coverImageUrls,
      fallbackImageUrl: coverImageUrl,
    );
    return InkWell(
      onTap: () async {
        final blocked = await blockPlaybackIfLocked(context, ref);
        if (blocked || !context.mounted) {
          return;
        }
        context.push(
          AppRoutes.player,
          extra: PlayerTrackData(
            id: id,
            title: title,
            artist: author,
            coverImageUrl: coverImageUrl,
            coverImageUrls: coverImageUrls,
            audioUrl: audioUrl,
            videoUrl: videoUrl,
            durationSeconds: durationSeconds,
            queue: queue,
            queueIndex: queueIndex,
            source: 'recommended',
          ),
        );
      },
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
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
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: _LoopingVideoOrImageArtwork(
                    videoUrl: videoUrl,
                    imageUrls: coverCandidates,
                    fallback: const _ArtworkPlaceholder(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              author,
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
            TrackAdvertisementNotice(visible: showAdvertisement),
          ],
        ),
      ),
    );
  }
}

class _ArtworkNetworkImage extends StatefulWidget {
  final List<String> imageUrls;

  const _ArtworkNetworkImage({
    required this.imageUrls,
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
      return const _ArtworkPlaceholder();
    }

    return Image.network(
      widget.imageUrls[_index],
      fit: BoxFit.cover,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) {
          return child;
        }
        return const _ArtworkPlaceholder(showLoader: true);
      },
      errorBuilder: (_, __, ___) {
        if (_index < widget.imageUrls.length - 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() => _index += 1);
          });
          return const _ArtworkPlaceholder(showLoader: true);
        }
        return const _ArtworkPlaceholder();
      },
    );
  }
}

class _ArtworkPlaceholder extends StatelessWidget {
  final bool showLoader;

  const _ArtworkPlaceholder({this.showLoader = false});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _defaultArtworkAsset,
          fit: BoxFit.cover,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black.withOpacity(0.26),
              ],
            ),
          ),
        ),
        if (showLoader)
          const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
      ],
    );
  }
}

class _GreenProgressBar extends StatelessWidget {
  final double value;

  const _GreenProgressBar({required this.value});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        children: [
          Container(
            height: 6,
            color: Colors.white.withOpacity(0.08),
          ),
          FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primaryGreen,
                    AppColors.accentGreen,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  final List<RecentItem> items;
  final bool showAdvertisement;

  const _RecentList({
    required this.items,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context) {
    final queueItems = items
        .map(
          (item) => PlayerQueueItem(
            id: item.id,
            title: item.title,
            artist: item.author,
            coverImageUrl: item.coverImageUrl,
            coverImageUrls: item.coverImageUrls,
            audioUrl: item.audioUrl,
            videoUrl: item.videoUrl,
            durationSeconds: item.durationSeconds,
            source: 'home',
          ),
        )
        .toList(growable: false);
    return Column(
      children: items.asMap().entries.map((entry) {
        return _RecentRow(
          item: entry.value,
          queue: queueItems,
          queueIndex: entry.key,
          showAdvertisement: showAdvertisement,
        );
      }).toList(),
    );
  }
}

class _RecentRow extends ConsumerWidget {
  final RecentItem item;
  final List<PlayerQueueItem> queue;
  final int queueIndex;
  final bool showAdvertisement;

  const _RecentRow({
    required this.item,
    required this.queue,
    required this.queueIndex,
    required this.showAdvertisement,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canPlay = item.audioUrl != null && item.audioUrl!.trim().isNotEmpty;
    final imageCandidates = resolveArtworkImageUrls(
      imageUrls: item.coverImageUrls,
      fallbackImageUrl: item.coverImageUrl,
    );
    return InkWell(
      onTap: !canPlay
          ? null
          : () async {
              final blocked = await blockPlaybackIfLocked(context, ref);
              if (blocked || !context.mounted) {
                return;
              }
              context.push(
                AppRoutes.player,
                extra: PlayerTrackData(
                  id: item.id,
                  title: item.title,
                  artist: item.author,
                  coverImageUrl: item.coverImageUrl,
                  coverImageUrls: item.coverImageUrls,
                  audioUrl: item.audioUrl,
                  videoUrl: item.videoUrl,
                  durationSeconds: item.durationSeconds,
                  queue: queue,
                  queueIndex: queueIndex,
                  source: 'home',
                ),
              );
            },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            imageCandidates.isEmpty
                ? _ArtworkBadge(label: item.artworkLabel, size: 52)
                : _RecentArtwork(
                    videoUrl: item.videoUrl,
                    imageUrls: imageCandidates,
                    fallbackLabel: item.artworkLabel,
                  ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.author,
                    style: AppTextStyles.subtitle.copyWith(fontSize: 12),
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

class _RecentArtwork extends StatefulWidget {
  final String? videoUrl;
  final List<String> imageUrls;
  final String fallbackLabel;

  const _RecentArtwork({
    required this.videoUrl,
    required this.imageUrls,
    required this.fallbackLabel,
  });

  @override
  State<_RecentArtwork> createState() => _RecentArtworkState();
}

class _RecentArtworkState extends State<_RecentArtwork> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _RecentArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrls != widget.imageUrls) {
      _index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.imageUrls.length) {
      return _ArtworkBadge(label: widget.fallbackLabel, size: 52);
    }

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.06),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: _LoopingVideoOrImageArtwork(
          videoUrl: widget.videoUrl,
          imageUrls: widget.imageUrls.skip(_index).toList(growable: false),
          fallback: _ArtworkBadge(label: widget.fallbackLabel, size: 52),
        ),
      ),
    );
  }
}

class _LoopingVideoOrImageArtwork extends StatelessWidget {
  final String? videoUrl;
  final List<String> imageUrls;
  final Widget fallback;

  const _LoopingVideoOrImageArtwork({
    required this.videoUrl,
    required this.imageUrls,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    final videoCandidates = resolveMediaUrlCandidates(videoUrl);
    if (videoCandidates.isNotEmpty) {
      return _LoopingNetworkVideo(
        videoUrls: videoCandidates,
        imageUrls: imageUrls,
        fallback: fallback,
      );
    }
    if (imageUrls.isNotEmpty) {
      return _ArtworkNetworkImage(imageUrls: imageUrls);
    }
    return fallback;
  }
}

class _LoopingNetworkVideo extends StatefulWidget {
  final List<String> videoUrls;
  final List<String> imageUrls;
  final Widget fallback;

  const _LoopingNetworkVideo({
    required this.videoUrls,
    required this.imageUrls,
    required this.fallback,
  });

  @override
  State<_LoopingNetworkVideo> createState() => _LoopingNetworkVideoState();
}

class _LoopingNetworkVideoState extends State<_LoopingNetworkVideo> {
  VideoPlayerController? _controller;
  bool _videoFailed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeVideo());
  }

  @override
  void didUpdateWidget(covariant _LoopingNetworkVideo oldWidget) {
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
        return _ArtworkNetworkImage(imageUrls: widget.imageUrls);
      }
      return widget.fallback;
    }
    return const Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Colors.black),
        Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ],
    );
  }
}

class _ArtworkBadge extends StatelessWidget {
  final String label;
  final double size;

  const _ArtworkBadge({required this.label, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.12),
            Colors.white.withOpacity(0.04),
          ],
        ),
      ),
      child: Center(
        child: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: size * 0.32,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final Color color;
  final double size;

  const _Glow({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withOpacity(0.0),
          ],
        ),
      ),
    );
  }
}

