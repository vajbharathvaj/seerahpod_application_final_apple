import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/library_api.dart';
import '../data/library_models.dart';

final libraryApiProvider = Provider<LibraryApi>((ref) {
  return LibraryApi();
});

final libraryPlaylistsProvider =
    FutureProvider<List<LibraryPlaylist>>((ref) async {
  final authState = ref.watch(authControllerProvider);
  return ref.watch(libraryApiProvider).getPlaylists(
        accessToken: authState.accessToken,
      );
});

final libraryTopPlaylistsProvider =
    FutureProvider<List<LibraryPlaylist>>((ref) async {
  final authState = ref.watch(authControllerProvider);
  return ref.watch(libraryApiProvider).getTopPlaylists(
        accessToken: authState.accessToken,
      );
});

final libraryPlaylistTracksProvider =
    FutureProvider.family<LibraryPlaylistTracksResult, String>(
        (ref, playlistId) async {
  final authState = ref.watch(authControllerProvider);
  return ref.watch(libraryApiProvider).getPlaylistTracks(
        playlistId: playlistId,
        accessToken: authState.accessToken,
      );
});
