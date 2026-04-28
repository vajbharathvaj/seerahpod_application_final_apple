import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/offline/offline_downloads_controller.dart';
import '../../../core/offline/offline_models.dart';
import '../../../core/paywall/playback_gate.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../player/presentation/player_track_data.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  static const int _lowStorageThresholdBytes = 50 * 1024 * 1024;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offlineState = ref.watch(offlineDownloadsControllerProvider);
    final tracks = offlineState.tracks;
    final completedTracks = tracks
        .where((track) => track.status == OfflineDownloadStatus.completed)
        .toList(growable: false);
    final lowStorage =
        (offlineState.freeBytes ?? (1 << 62)) < _lowStorageThresholdBytes;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: const Text('Offline Songs'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: () async {
                await ref
                    .read(offlineDownloadsControllerProvider.notifier)
                    .refresh();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  _StorageCard(
                    usedBytes: offlineState.usedBytes,
                    freeBytes: offlineState.freeBytes,
                    totalBytes: offlineState.totalBytes,
                  ),
                  if (lowStorage) ...[
                    const SizedBox(height: 12),
                    _LowStorageWarning(
                      freeBytes: offlineState.freeBytes ?? 0,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _ActionRow(
                    label: 'Clear completed',
                    action: 'Clear',
                    onTap: () => ref
                        .read(offlineDownloadsControllerProvider.notifier)
                        .clearCompleted(),
                    accent: const Color(0xFFD07C7C),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Your tracks',
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary.withOpacity(0.9),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (tracks.isEmpty)
                    const _EmptyState()
                  else
                    ...tracks.map(
                      (track) => _DownloadRow(
                        track: track,
                        onTap: () {
                          if (track.status != OfflineDownloadStatus.completed) {
                            return;
                          }
                          unawaited((() async {
                            final blocked =
                                await blockPlaybackIfLocked(context, ref);
                            if (blocked || !context.mounted) {
                              return;
                            }

                            final queue = completedTracks
                                .map(
                                  (item) => PlayerQueueItem(
                                    id: item.trackId,
                                    title: item.title,
                                    artist: item.artist,
                                    coverImageUrl: item.coverImageUrl,
                                    coverImageUrls: item.coverImageUrls,
                                    audioUrl: item.remoteAudioUrl,
                                    videoUrl: item.videoUrl,
                                    durationSeconds: item.durationSeconds,
                                    source: item.source,
                                  ),
                                )
                                .toList(growable: false);
                            final selectedIndex = math.max(
                              0,
                              queue.indexWhere(
                                  (entry) => entry.id == track.trackId),
                            );
                            context.push(
                              AppRoutes.player,
                              extra: PlayerTrackData(
                                id: track.trackId,
                                title: track.title,
                                artist: track.artist,
                                coverImageUrl: track.coverImageUrl,
                                coverImageUrls: track.coverImageUrls,
                                audioUrl: track.remoteAudioUrl,
                                videoUrl: track.videoUrl,
                                durationSeconds: track.durationSeconds,
                                queue: queue,
                                queueIndex: selectedIndex,
                                source: track.source,
                              ),
                            );
                          })());
                        },
                        onRetry: () => ref
                            .read(offlineDownloadsControllerProvider.notifier)
                            .retry(track.trackId),
                        onDelete: () => ref
                            .read(offlineDownloadsControllerProvider.notifier)
                            .remove(track.trackId),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({
    required this.usedBytes,
    required this.freeBytes,
    required this.totalBytes,
  });

  final int usedBytes;
  final int? freeBytes;
  final int? totalBytes;

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    final mb = kb / 1024;
    if (mb < 1024) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final resolvedTotal = totalBytes;
    final progress = resolvedTotal == null || resolvedTotal <= 0
        ? 0.0
        : (usedBytes / resolvedTotal).clamp(0.0, 1.0);
    final availableLabel =
        freeBytes == null ? 'Unknown' : _formatBytes(freeBytes!);
    final totalLabel =
        resolvedTotal == null ? 'Unknown' : _formatBytes(resolvedTotal);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Colors.white.withOpacity(0.05),
        border: Border.all(
          color: Colors.white.withOpacity(0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Storage usage',
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${_formatBytes(usedBytes)} used - $availableLabel free of $totalLabel',
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white.withOpacity(0.08),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.glowGreen),
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStorageWarning extends StatelessWidget {
  const _LowStorageWarning({required this.freeBytes});

  final int freeBytes;

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFFD07C7C).withOpacity(0.15),
        border: Border.all(color: const Color(0xFFD07C7C).withOpacity(0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFD07C7C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Low space detected (${_formatBytes(freeBytes)} free). Keep at least 50 MB free to avoid failed downloads.',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final String label;
  final String action;
  final VoidCallback onTap;
  final Color? accent;

  const _ActionRow({
    required this.label,
    required this.action,
    required this.onTap,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? AppColors.glowGreen;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Colors.white.withOpacity(0.03),
          border: Border.all(
            color: Colors.white.withOpacity(0.06),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.brandTitle.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              action,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadRow extends StatelessWidget {
  const _DownloadRow({
    required this.track,
    required this.onTap,
    required this.onRetry,
    required this.onDelete,
  });

  final OfflineTrack track;
  final VoidCallback onTap;
  final VoidCallback onRetry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final subtitle = _buildSubtitle();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.03),
          border: Border.all(
            color: Colors.white.withOpacity(0.05),
          ),
        ),
        child: Row(
          children: [
            _StatusIcon(
              status: track.status,
              progress: track.downloadProgress,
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
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                  ),
                  if (track.status == OfflineDownloadStatus.downloading ||
                      track.status == OfflineDownloadStatus.queued) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        value: track.downloadProgress <= 0
                            ? null
                            : track.downloadProgress.clamp(0.0, 1.0),
                        backgroundColor: Colors.white.withOpacity(0.08),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.glowGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert,
                color: AppColors.textSecondary.withOpacity(0.6),
              ),
              onSelected: (value) {
                if (value == 'retry') {
                  onRetry();
                  return;
                }
                if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => [
                if (track.status == OfflineDownloadStatus.failed)
                  const PopupMenuItem<String>(
                    value: 'retry',
                    child: Text('Retry'),
                  ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('Remove'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _buildSubtitle() {
    final artist =
        track.artist.trim().isEmpty ? 'Unknown speaker' : track.artist;
    switch (track.status) {
      case OfflineDownloadStatus.completed:
        return '$artist - Downloaded';
      case OfflineDownloadStatus.downloading:
        final percent = (track.downloadProgress * 100).clamp(0.0, 100.0);
        return '$artist - Downloading ${percent.toStringAsFixed(0)}%';
      case OfflineDownloadStatus.queued:
        return '$artist - Queued';
      case OfflineDownloadStatus.failed:
        final error = (track.lastError ?? '').trim();
        return error.isEmpty ? '$artist - Failed' : '$artist - $error';
    }
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({
    required this.status,
    required this.progress,
  });

  final OfflineDownloadStatus status;
  final double progress;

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
        color = const Color(0xFFD07C7C);
        break;
      case OfflineDownloadStatus.downloading:
      case OfflineDownloadStatus.queued:
        icon = Icons.downloading_rounded;
        color = AppColors.glowGreen;
        break;
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.white.withOpacity(0.06),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (status == OfflineDownloadStatus.downloading ||
              status == OfflineDownloadStatus.queued)
            SizedBox(
              width: 30,
              height: 30,
              child: CircularProgressIndicator(
                value: progress <= 0 ? null : progress.clamp(0.0, 1.0),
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
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.03),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Text(
        'No offline songs yet. Use the download button in player to save tracks.',
        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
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
