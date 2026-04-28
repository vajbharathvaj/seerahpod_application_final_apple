const String likedSongsPlaylistId = '00000000-0000-0000-0000-00000000f00d';

class LibraryPlaylist {
  final String id;
  final String title;
  final String? description;
  final String? coverImageUrl;
  final List<String> previewCoverImageUrls;
  final String visibility;
  final int trackCount;
  final int clickCount;
  final DateTime? createdAt;

  const LibraryPlaylist({
    required this.id,
    required this.title,
    this.description,
    this.coverImageUrl,
    this.previewCoverImageUrls = const [],
    required this.visibility,
    required this.trackCount,
    this.clickCount = 0,
    this.createdAt,
  });
}

class LibraryPlaylistsPage {
  final List<LibraryPlaylist> items;
  final int totalCount;
  final int offset;
  final int limit;
  final bool hasMore;
  final int? nextOffset;

  const LibraryPlaylistsPage({
    required this.items,
    required this.totalCount,
    required this.offset,
    required this.limit,
    required this.hasMore,
    required this.nextOffset,
  });
}

class LibraryPlaylistTrack {
  final String id;
  final String title;
  final String author;
  final String? audioUrl;
  final String? videoUrl;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final int? durationSeconds;
  final int position;

  const LibraryPlaylistTrack({
    required this.id,
    required this.title,
    required this.author,
    this.audioUrl,
    this.videoUrl,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.durationSeconds,
    required this.position,
  });
}

class LibraryTrackItem {
  final String id;
  final String title;
  final String author;
  final String? audioUrl;
  final String? videoUrl;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final int? durationSeconds;
  final String? categoryName;

  const LibraryTrackItem({
    required this.id,
    required this.title,
    required this.author,
    this.audioUrl,
    this.videoUrl,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.durationSeconds,
    this.categoryName,
  });
}

class LibraryTracksPage {
  final List<LibraryTrackItem> items;
  final int totalCount;
  final int offset;
  final int limit;
  final bool hasMore;
  final int? nextOffset;

  const LibraryTracksPage({
    required this.items,
    required this.totalCount,
    required this.offset,
    required this.limit,
    required this.hasMore,
    required this.nextOffset,
  });
}

class LibraryPlaylistTracksResult {
  final LibraryPlaylist playlist;
  final List<LibraryPlaylistTrack> tracks;

  const LibraryPlaylistTracksResult({
    required this.playlist,
    required this.tracks,
  });
}
