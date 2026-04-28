class PlayerQueueItem {
  final String? id;
  final String title;
  final String artist;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final String? source;

  const PlayerQueueItem({
    this.id,
    required this.title,
    required this.artist,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
    this.source,
  });
}

class PlayerTrackData {
  final String? id;
  final String title;
  final String artist;
  final String? coverImageUrl;
  final List<String> coverImageUrls;
  final String? audioUrl;
  final String? videoUrl;
  final int? durationSeconds;
  final int? initialPositionSeconds;
  final List<PlayerQueueItem>? queue;
  final int? queueIndex;
  final String? source;

  const PlayerTrackData({
    this.id,
    required this.title,
    required this.artist,
    this.coverImageUrl,
    this.coverImageUrls = const [],
    this.audioUrl,
    this.videoUrl,
    this.durationSeconds,
    this.initialPositionSeconds,
    this.queue,
    this.queueIndex,
    this.source,
  });
}
