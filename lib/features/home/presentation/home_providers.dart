import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/playback_activity_bus.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/api_home_repository.dart';
import '../data/home_models.dart';
import '../data/home_repository.dart';

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return ApiHomeRepository();
});

final playbackTrackStartedProvider = StreamProvider<int>((ref) {
  return PlaybackActivityBus.instance.stream;
});

final continueListeningProvider =
    FutureProvider.autoDispose<List<ListeningItem>>((ref) async {
  ref.watch(playbackTrackStartedProvider);
  final authState = ref.watch(authControllerProvider);
  return ref.watch(homeRepositoryProvider).getContinueListening(
        accessToken: authState.accessToken,
      );
});

final recommendationsProvider =
    FutureProvider<List<RecommendationSection>>((ref) async {
  final authState = ref.watch(authControllerProvider);
  return ref.watch(homeRepositoryProvider).getRecommendations(
        userId: authState.user?.id,
        accessToken: authState.accessToken,
      );
});

final trendingProvider = FutureProvider<List<PodcastItem>>((ref) async {
  final authState = ref.watch(authControllerProvider);
  return ref.watch(homeRepositoryProvider).getTrending(
        accessToken: authState.accessToken,
      );
});

final recentlyPlayedProvider =
    FutureProvider.autoDispose<List<RecentItem>>((ref) async {
  ref.watch(playbackTrackStartedProvider);
  final authState = ref.watch(authControllerProvider);
  return ref.watch(homeRepositoryProvider).getRecentlyPlayed(
        accessToken: authState.accessToken,
      );
});
