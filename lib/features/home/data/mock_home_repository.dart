import 'home_models.dart';
import 'home_repository.dart';

class MockHomeRepository implements HomeRepository {
  @override
  Future<List<ListeningItem>> getContinueListening({
    String? accessToken,
  }) async {
    return const [
      ListeningItem(
        id: 'mock-continue-1',
        title: 'The Future of Sound',
        author: 'Seerah Originals',
        progress: 0.62,
        artworkLabel: 'FS',
        audioUrl: 'https://cdn.example.com/mock-continue-1.mp3',
        durationSeconds: 1800,
        resumePositionSeconds: 1116,
      ),
      ListeningItem(
        id: 'mock-continue-2',
        title: 'Midnight Walks',
        author: 'Urban Echoes',
        progress: 0.35,
        artworkLabel: 'MW',
        audioUrl: 'https://cdn.example.com/mock-continue-2.mp3',
        durationSeconds: 1500,
        resumePositionSeconds: 525,
      ),
      ListeningItem(
        id: 'mock-continue-3',
        title: 'Faith & Focus',
        author: 'Seerah Pod',
        progress: 0.82,
        artworkLabel: 'FF',
        audioUrl: 'https://cdn.example.com/mock-continue-3.mp3',
        durationSeconds: 2100,
        resumePositionSeconds: 1722,
      ),
    ];
  }

  @override
  Future<List<RecommendationSection>> getRecommendations({
    String? userId,
    String? accessToken,
  }) async {
    return const [
      RecommendationSection(
        ruleKey: 'recently_added',
        name: 'Recently Added',
        priority: 1,
        items: [
          RecommendationItem(
            id: 'mock-recent-1',
            title: 'Deep Study Mix',
            author: 'Ambient Flow',
            artworkLabel: 'DS',
          ),
          RecommendationItem(
            id: 'mock-recent-2',
            title: 'Stories at Night',
            author: 'Calm Voices',
            artworkLabel: 'SN',
          ),
        ],
      ),
      RecommendationSection(
        ruleKey: 'top_played',
        name: 'Top Played',
        priority: 2,
        items: [
          RecommendationItem(
            id: 'mock-top-1',
            title: 'Signal & Silence',
            author: 'Soundcraft',
            artworkLabel: 'SS',
          ),
        ],
      ),
    ];
  }

  @override
  Future<List<PodcastItem>> getTrending({
    String? accessToken,
  }) async {
    return const [
      PodcastItem(
        title: 'The Modern Seerah',
        author: 'Seerah Pod',
        artworkLabel: 'MS',
      ),
      PodcastItem(
        title: 'Mindful Minutes',
        author: 'Daily Calm',
        artworkLabel: 'MM',
      ),
      PodcastItem(
        title: 'Hidden Frequencies',
        author: 'Signal Lab',
        artworkLabel: 'HF',
      ),
    ];
  }

  @override
  Future<List<RecentItem>> getRecentlyPlayed({
    String? accessToken,
  }) async {
    return const [
      RecentItem(
        id: 'mock-recently-played-1',
        title: 'The Quiet Mind',
        author: 'Seerah Pod',
        artworkLabel: 'QM',
        audioUrl: 'https://cdn.example.com/mock-recent-1.mp3',
        durationSeconds: 1440,
        progress: 0.42,
      ),
      RecentItem(
        id: 'mock-recently-played-2',
        title: 'Night Drive',
        author: 'Seerah Pod',
        artworkLabel: 'ND',
        audioUrl: 'https://cdn.example.com/mock-recent-2.mp3',
        durationSeconds: 1860,
        progress: 0.63,
      ),
      RecentItem(
        id: 'mock-recently-played-3',
        title: 'Pilgrim Notes',
        author: 'Seerah Pod',
        artworkLabel: 'PN',
        audioUrl: 'https://cdn.example.com/mock-recent-3.mp3',
        durationSeconds: 1320,
        progress: 0.75,
      ),
      RecentItem(
        id: 'mock-recently-played-4',
        title: 'Ocean Tones',
        author: 'Seerah Pod',
        artworkLabel: 'OT',
        audioUrl: 'https://cdn.example.com/mock-recent-4.mp3',
        durationSeconds: 1650,
        progress: 0.27,
      ),
    ];
  }
}
