class ListeningItem {
  final String id;
  final String title;
  final String author;
  final double progress;
  final String artworkLabel;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final int? resumePositionSeconds;

  const ListeningItem({
    required this.id,
    required this.title,
    required this.author,
    required this.progress,
    required this.artworkLabel,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
    this.resumePositionSeconds,
  });
}

class RecommendationItem {
  final String id;
  final String title;
  final String author;
  final String artworkLabel;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;

  const RecommendationItem({
    required this.id,
    required this.title,
    required this.author,
    required this.artworkLabel,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
  });
}

class RecommendationSection {
  final String ruleKey;
  final String name;
  final int priority;
  final List<RecommendationItem> items;

  const RecommendationSection({
    required this.ruleKey,
    required this.name,
    required this.priority,
    required this.items,
  });
}

class PodcastItem {
  final String title;
  final String author;
  final String artworkLabel;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;

  const PodcastItem({
    required this.title,
    required this.author,
    required this.artworkLabel,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
  });
}

class RecentItem {
  final String id;
  final String title;
  final String author;
  final String artworkLabel;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final double progress;

  const RecentItem({
    required this.id,
    required this.title,
    required this.author,
    required this.artworkLabel,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
    this.progress = 0,
  });
}
