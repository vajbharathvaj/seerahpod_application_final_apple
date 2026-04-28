class AppRoutes {
  static const String splash = '/';
  static const String auth = '/auth';
  static const String oauth = '/auth/oauth';
  static const String emailLogin = '/auth/email';
  static const String home = '/home';
  static const String search = '/search';
  static const String searchCategory = '/search/category/:id';
  static const String library = '/library';
  static const String libraryPlaylists = '/library/playlists';
  static const String libraryPlaylist = '/library/playlists/:id';
  static const String libraryPodcasts = '/library/podcasts';
  static const String libraryArtists = '/library/artists';
  static const String libraryAlbums = '/library/albums';
  static const String librarySongs = '/library/songs';
  static const String player = '/player';
  static const String profile = '/profile';
  static const String account = '/profile/account';
  static const String subscription = '/profile/subscription';
  static const String playback = '/profile/playback';
  static const String downloads = '/profile/downloads';
  static const String notifications = '/profile/notifications';
  static const String notificationDetail = '/profile/notifications/:id';
  static const String privacy = '/profile/privacy';
  static const String help = '/profile/help';
  static const String supportChat = '/profile/help/chat';
  static const String about = '/profile/about';
  static const String aboutTermsConditions = '/profile/about/terms-conditions';
  static const String aboutPrivacyPolicy = '/profile/about/privacy-policy';
  static const String activity = '/profile/activity';
  static const String planUpgrade = '/plan-upgrade';

  static String searchCategoryById({
    required String id,
    String? name,
  }) {
    final safeId = id.trim();
    if (name == null || name.trim().isEmpty) {
      return '/search/category/$safeId';
    }
    final encodedName = Uri.encodeQueryComponent(name.trim());
    return '/search/category/$safeId?name=$encodedName';
  }

  static String libraryPlaylistById({
    required String id,
    String? name,
  }) {
    final safeId = id.trim();
    if (name == null || name.trim().isEmpty) {
      return '/library/playlists/$safeId';
    }
    final encodedName = Uri.encodeQueryComponent(name.trim());
    return '/library/playlists/$safeId?name=$encodedName';
  }
}
