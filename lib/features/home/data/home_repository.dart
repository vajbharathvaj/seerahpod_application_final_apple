import 'home_models.dart';

abstract class HomeRepository {
  Future<List<ListeningItem>> getContinueListening({
    String? accessToken,
  });
  Future<List<RecommendationSection>> getRecommendations({
    String? userId,
    String? accessToken,
  });
  Future<List<PodcastItem>> getTrending({
    String? accessToken,
  });
  Future<List<RecentItem>> getRecentlyPlayed({
    String? accessToken,
  });
}
