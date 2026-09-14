import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../audio/audio_providers.dart';
import '../audio/seerah_audio_handler.dart';
import '../paywall/playback_gate.dart';
import '../routing/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/media_url.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  static const String _defaultArtworkAsset = 'assets/images/notilogo.png';

  bool _canUseNetworkImage(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  Duration _safeInitialPosition(AudioHandler handler) {
    try {
      return handler.playbackState.value.position;
    } catch (_) {
      return Duration.zero;
    }
  }

  MediaItem? _safeCurrentMediaItem(AudioHandler handler) {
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
    required AudioHandler handler,
  }) {
    if (width <= 0 || duration <= Duration.zero) {
      return;
    }
    final ratio = (localDx / width).clamp(0.0, 1.0);
    final targetMs = (duration.inMilliseconds * ratio).round();
    handler.seek(Duration(milliseconds: targetMs));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(audioHandlerProvider);

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      initialData: _safeCurrentMediaItem(handler),
      builder: (context, snapshot) {
        final item = snapshot.data;
        if (item == null) {
          return const SizedBox.shrink();
        }

        final artist = (item.artist ?? '').trim().isEmpty
            ? 'Unknown speaker'
            : item.artist!;

        final resolvedArtwork = resolveMediaUrl(item.artUri?.toString());
        final artworkUrl =
            _canUseNetworkImage(resolvedArtwork) ? resolvedArtwork : null;
        final initialPosition = _safeInitialPosition(handler);

        return StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          builder: (context, playbackSnapshot) {
            final playbackState = playbackSnapshot.data;
            final playing = playbackState?.playing ?? false;
            final processingState =
                playbackState?.processingState ?? AudioProcessingState.idle;
            final isLoadingState =
                processingState == AudioProcessingState.loading ||
                    processingState == AudioProcessingState.buffering;

            return Positioned(
              left: 16,
              right: 16,
              bottom: 5,
              child: InkWell(
                onTap: () {
                  unawaited((() async {
                    final blocked = await blockPlaybackIfLocked(context, ref);
                    if (blocked || !context.mounted) {
                      return;
                    }
                    context.push(AppRoutes.player);
                  })());
                },
                borderRadius: BorderRadius.circular(20),
                splashColor: AppColors.primaryGreen.withOpacity(0.18),
                highlightColor: AppColors.primaryGreen.withOpacity(0.08),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  constraints: const BoxConstraints(minHeight: 72),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF16201C),
                        Color(0xFF0C1512),
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.primaryGreen.withOpacity(0.12),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.55),
                        blurRadius: 22,
                        offset: const Offset(0, 12),
                      ),
                      BoxShadow(
                        color: AppColors.primaryGreen.withOpacity(0.18),
                        blurRadius: 20,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        child: Container(
                          height: 1,
                          color: AppColors.primaryGreen.withOpacity(0.08),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _ArtworkThumb(
                            imageUrl: artworkUrl,
                            defaultArtworkAsset: _defaultArtworkAsset,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.brandTitle.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        AppColors.textPrimary.withOpacity(0.98),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.subtitle.copyWith(
                                    fontSize: 11,
                                    color: AppColors.textSecondary
                                        .withOpacity(0.85),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                StreamBuilder<Duration>(
                                  stream: AudioService.position,
                                  initialData: initialPosition,
                                  builder: (context, snapshot) {
                                    final position =
                                        snapshot.data ?? initialPosition;
                                    final duration =
                                        item.duration ?? Duration.zero;
                                    final safePosition =
                                        duration > Duration.zero &&
                                                position > duration
                                            ? duration
                                            : position;
                                    final progress =
                                        duration.inMilliseconds <= 0
                                            ? 0.0
                                            : (safePosition.inMilliseconds /
                                                    duration.inMilliseconds)
                                                .clamp(0.0, 1.0);

                                    return LayoutBuilder(
                                      builder: (context, constraints) {
                                        return GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTapDown: (details) {
                                            _seekFromOffset(
                                              localDx: details.localPosition.dx,
                                              width: constraints.maxWidth,
                                              duration: duration,
                                              handler: handler,
                                            );
                                          },
                                          onHorizontalDragStart: (details) {
                                            _seekFromOffset(
                                              localDx: details.localPosition.dx,
                                              width: constraints.maxWidth,
                                              duration: duration,
                                              handler: handler,
                                            );
                                          },
                                          onHorizontalDragUpdate: (details) {
                                            _seekFromOffset(
                                              localDx: details.localPosition.dx,
                                              width: constraints.maxWidth,
                                              duration: duration,
                                              handler: handler,
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 5),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Container(
                                                height: 4,
                                                color: Colors.white
                                                    .withOpacity(0.14),
                                                child: FractionallySizedBox(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  widthFactor: progress,
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      gradient:
                                                          const LinearGradient(
                                                        colors: [
                                                          AppColors
                                                              .primaryGreen,
                                                          AppColors.accentGreen,
                                                        ],
                                                      ),
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: AppColors
                                                              .primaryGreen
                                                              .withOpacity(0.5),
                                                          blurRadius: 8,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          InkWell(
                            onTap: () {
                              unawaited((() async {
                                if (playing) {
                                  await handler.pause();
                                  return;
                                }
                                final blocked =
                                    await blockPlaybackIfLocked(context, ref);
                                if (blocked) {
                                  return;
                                }
                                await handler.play();
                              })());
                            },
                            borderRadius: BorderRadius.circular(24),
                            splashColor:
                                AppColors.primaryGreen.withOpacity(0.2),
                            highlightColor:
                                AppColors.primaryGreen.withOpacity(0.1),
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primaryGreen,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primaryGreen
                                        .withOpacity(0.35),
                                    blurRadius: 10,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: Icon(
                                playing ? Icons.pause : Icons.play_arrow,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => handler.customAction(
                              SeerahAudioHandler.actionDismissPlayer,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            splashColor:
                                AppColors.primaryGreen.withOpacity(0.12),
                            highlightColor:
                                AppColors.primaryGreen.withOpacity(0.06),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.08),
                              ),
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: AppColors.textSecondary.withOpacity(0.9),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (isLoadingState)
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: const SizedBox(
                              height: 2.5,
                              child: LinearProgressIndicator(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ArtworkThumb extends StatelessWidget {
  final String? imageUrl;
  final String defaultArtworkAsset;

  const _ArtworkThumb({
    required this.imageUrl,
    required this.defaultArtworkAsset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: AppColors.primaryGreen.withOpacity(0.12),
        border: Border.all(
          color: AppColors.primaryGreen.withOpacity(0.4),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: imageUrl == null
            ? Image.asset(defaultArtworkAsset, fit: BoxFit.cover)
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) {
                    return child;
                  }
                  return Image.asset(defaultArtworkAsset, fit: BoxFit.cover);
                },
                errorBuilder: (_, __, ___) =>
                    Image.asset(defaultArtworkAsset, fit: BoxFit.cover),
              ),
      ),
    );
  }
}
