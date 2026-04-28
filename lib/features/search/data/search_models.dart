class SearchTrack {
  final String id;
  final String title;
  final String author;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final String categoryName;

  const SearchTrack({
    required this.id,
    required this.title,
    required this.author,
    required this.coverImageUrl,
    this.coverImageUrls = const [],
    required this.audioUrl,
    this.videoUrl,
    required this.durationSeconds,
    required this.categoryName,
  });
}

class SearchCategory {
  final String id;
  final String name;
  final int trackCount;

  const SearchCategory({
    required this.id,
    required this.name,
    required this.trackCount,
  });
}

class SearchSuggestion {
  final String query;
  final int searchCount;

  const SearchSuggestion({
    required this.query,
    required this.searchCount,
  });
}

class CategoryTracksResult {
  final SearchCategory category;
  final List<SearchTrack> tracks;
  final int totalCount;
  final int offset;
  final int limit;
  final bool hasMore;
  final int? nextOffset;

  const CategoryTracksResult({
    required this.category,
    required this.tracks,
    required this.totalCount,
    required this.offset,
    required this.limit,
    required this.hasMore,
    required this.nextOffset,
  });
}
