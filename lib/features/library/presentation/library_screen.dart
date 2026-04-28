import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/media_url.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/library_models.dart';
import 'library_providers.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(libraryPlaylistsProvider);
    final topPlaylists = ref.watch(libraryTopPlaylistsProvider);

    void openPlaylist(LibraryPlaylist playlist) {
      final accessToken = ref.read(authControllerProvider).accessToken;
      if (playlist.id != likedSongsPlaylistId) {
        unawaited(
          ref.read(libraryApiProvider).trackPlaylistClick(
                playlistId: playlist.id,
                accessToken: accessToken,
                source: 'library',
                devicePlatform: 'android',
              ),
        );
      }
      context.push(
        AppRoutes.libraryPlaylistById(
          id: playlist.id,
          name: playlist.title,
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
                  children: [
                    const _HeaderRow(),
                    const SizedBox(height: 18),
                    const _SectionList(),
                    const SizedBox(height: 22),
                    const _SectionTitle(title: 'Recently Added'),
                    const SizedBox(height: 12),
                    playlists.when(
                      data: (items) => items.isEmpty
                          ? const _StatusCard(
                              message: 'No playlists available yet.',
                            )
                          : _RecentlyAddedRow(
                              items: items,
                              onPlaylistTap: openPlaylist,
                            ),
                      loading: () => const _StatusCard(
                        message: 'Loading playlists...',
                      ),
                      error: (_, __) => const _StatusCard(
                        message: 'Failed to load playlists.',
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionTitle(title: 'Top Playlists'),
                    const SizedBox(height: 12),
                    topPlaylists.when(
                      data: (items) => items.isEmpty
                          ? const _StatusCard(
                              message: 'No top playlists yet.',
                            )
                          : _PlaylistList(
                              items: items,
                              onPlaylistTap: openPlaylist,
                            ),
                      loading: () => const _StatusCard(
                        message: 'Loading top playlists...',
                      ),
                      error: (_, __) => const _StatusCard(
                        message: 'Failed to load top playlists.',
                      ),
                    ),
                  ],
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

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        Text(
          'Library',
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.tune),
          color: AppColors.textSecondary,
          onPressed: () {},
        ),
      ],
    );
  }
}

class _SectionList extends StatelessWidget {
  const _SectionList();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: const [
        _SectionRow(icon: Icons.queue_music, label: 'Playlists'),
        _SectionRow(icon: Icons.mic_none, label: 'Podcasts'),
        _SectionRow(icon: Icons.music_note, label: 'All tracks'),
      ],
    );
  }
}

class _SectionRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        switch (label) {
          case 'Playlists':
            context.push(AppRoutes.libraryPlaylists);
            break;
          case 'Podcasts':
            context.push(AppRoutes.libraryPodcasts);
            break;
          case 'All tracks':
            context.push(AppRoutes.librarySongs);
            break;
        }
      },
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: AppColors.iconInactive.withOpacity(0.9)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.brandTitle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary.withOpacity(0.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTextStyles.brandTitle.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary.withOpacity(0.9),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String message;

  const _StatusCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(
          color: Colors.white.withOpacity(0.08),
        ),
      ),
      child: Text(
        message,
        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
      ),
    );
  }
}

class _RecentlyAddedRow extends StatelessWidget {
  final List<LibraryPlaylist> items;
  final ValueChanged<LibraryPlaylist> onPlaylistTap;

  const _RecentlyAddedRow({
    required this.items,
    required this.onPlaylistTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) => _LibraryCard(
          playlist: items[index],
          index: index,
          onTap: () => onPlaylistTap(items[index]),
        ),
      ),
    );
  }
}

class _LibraryCard extends StatelessWidget {
  final LibraryPlaylist playlist;
  final int index;
  final VoidCallback onTap;

  const _LibraryCard({
    required this.playlist,
    required this.index,
    required this.onTap,
  });

  static const _palette = [
    [Color(0xFF0F2A22), Color(0xFF060B0A)],
    [Color(0xFF143237), Color(0xFF0B1516)],
    [Color(0xFF1B2B1F), Color(0xFF0E1411)],
    [Color(0xFF113028), Color(0xFF0A1512)],
    [Color(0xFF123136), Color(0xFF0A1214)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _palette[index % _palette.length];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 130,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: _PlaylistCoverCollage(
                  previewImageUrls: playlist.previewCoverImageUrls,
                  fallbackImageUrl: playlist.coverImageUrl,
                  borderRadius: 16,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              playlist.title,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              _playlistSubtitle(playlist),
              style: AppTextStyles.subtitle.copyWith(fontSize: 11),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistList extends StatelessWidget {
  final List<LibraryPlaylist> items;
  final ValueChanged<LibraryPlaylist> onPlaylistTap;

  const _PlaylistList({
    required this.items,
    required this.onPlaylistTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: items.asMap().entries.map((entry) {
        return _PlaylistRow(
          playlist: entry.value,
          index: entry.key,
          onTap: () => onPlaylistTap(entry.value),
        );
      }).toList(growable: false),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  final LibraryPlaylist playlist;
  final int index;
  final VoidCallback onTap;

  const _PlaylistRow({
    required this.playlist,
    required this.index,
    required this.onTap,
  });

  static const _palette = [
    [Color(0xFF113028), Color(0xFF0A1512)],
    [Color(0xFF123136), Color(0xFF0A1214)],
    [Color(0xFF1A2B22), Color(0xFF0D1410)],
    [Color(0xFF0F2A22), Color(0xFF060B0A)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _palette[index % _palette.length];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.04),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
              ),
              child: _PlaylistCoverCollage(
                previewImageUrls: playlist.previewCoverImageUrls,
                fallbackImageUrl: playlist.coverImageUrl,
                borderRadius: 14,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.title,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _playlistSubtitle(playlist),
                    style: AppTextStyles.subtitle.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistCoverCollage extends StatelessWidget {
  final List<String> previewImageUrls;
  final String? fallbackImageUrl;
  final double borderRadius;

  const _PlaylistCoverCollage({
    required this.previewImageUrls,
    required this.fallbackImageUrl,
    required this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final sources = <String>[];
    for (final raw in previewImageUrls) {
      final value = raw.trim();
      if (value.isNotEmpty && !sources.contains(value)) {
        sources.add(value);
      }
      if (sources.length >= 4) {
        break;
      }
    }
    final fallback = (fallbackImageUrl ?? '').trim();
    if (sources.length < 4 &&
        fallback.isNotEmpty &&
        !sources.contains(fallback)) {
      sources.add(fallback);
    }
    final normalized = List<String?>.generate(
      4,
      (index) => index < sources.length ? sources[index] : null,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        itemCount: 4,
        itemBuilder: (context, index) => _PlaylistCoverTile(
          rawImageUrl: normalized[index],
        ),
      ),
    );
  }
}

class _PlaylistCoverTile extends StatelessWidget {
  final String? rawImageUrl;

  const _PlaylistCoverTile({
    required this.rawImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final candidates = resolveMediaUrlCandidates(rawImageUrl);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
      ),
      child: candidates.isEmpty
          ? Icon(
              Icons.music_note,
              size: 14,
              color: AppColors.iconInactive.withOpacity(0.75),
            )
          : _NetworkArtwork(
              imageUrls: candidates,
            ),
    );
  }
}

class _NetworkArtwork extends StatefulWidget {
  final List<String> imageUrls;

  const _NetworkArtwork({
    required this.imageUrls,
  });

  @override
  State<_NetworkArtwork> createState() => _NetworkArtworkState();
}

class _NetworkArtworkState extends State<_NetworkArtwork> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _NetworkArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrls != widget.imageUrls) {
      _index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.imageUrls.length) {
      return const Icon(
        Icons.music_note,
        size: 14,
        color: AppColors.iconInactive,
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
        return const Icon(
          Icons.music_note,
          size: 14,
          color: AppColors.iconInactive,
        );
      },
    );
  }
}

String _playlistSubtitle(LibraryPlaylist playlist) {
  final count = playlist.trackCount;
  final trackLabel = count == 1 ? '1 track' : '$count tracks';
  return 'Playlist - $trackLabel';
}
