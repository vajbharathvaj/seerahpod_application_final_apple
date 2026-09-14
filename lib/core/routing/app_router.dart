import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_screen.dart';
import '../../features/auth/email_login_screen.dart';
import '../../features/auth/oauth_screen.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/library/presentation/library_section_screens.dart';
import '../../features/library/presentation/playlist_tracks_screen.dart';
import '../../features/player/presentation/player_screen.dart';
import '../../features/player/presentation/player_track_data.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/search/presentation/category_tracks_screen.dart';
import '../../features/profile/presentation/about_screen.dart';
import '../../features/profile/presentation/account_screen.dart';
import '../../features/profile/presentation/activity_screen.dart';
import '../../features/profile/presentation/downloads_screen.dart';
import '../../features/profile/presentation/help_support_screen.dart';
import '../../features/profile/presentation/support_chat_screen.dart';
import '../../features/profile/presentation/notification_detail_screen.dart';
import '../../features/profile/presentation/notifications_screen.dart';
import '../../features/profile/presentation/plan_upgrade_screen.dart';
import '../../features/profile/presentation/playback_settings_screen.dart';
import '../../features/profile/presentation/privacy_security_screen.dart';
import '../../features/profile/presentation/privacy_policy_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/subscription_screen.dart';
import '../../features/profile/presentation/terms_conditions_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../widgets/app_shell.dart';
import 'app_routes.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<int>(0);
  ref.onDispose(refreshNotifier.dispose);
  ref.listen<AuthState>(authControllerProvider, (_, __) {
    refreshNotifier.value++;
  });

  const publicPaths = {
    AppRoutes.splash,
    AppRoutes.auth,
    AppRoutes.emailLogin,
    AppRoutes.oauth,
  };

  return GoRouter(
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: true,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isPublic = publicPaths.contains(location);
      final isAuthenticated = authState.isAuthenticated;

      if (isAuthenticated && isPublic) {
        return AppRoutes.home;
      }

      if (!isAuthenticated && !isPublic) {
        return AppRoutes.auth;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.auth,
        builder: (context, state) => const AuthScreen(),
        routes: [
          GoRoute(
            path: 'oauth',
            builder: (context, state) => const OAuthScreen(),
          ),
          GoRoute(
            path: 'email',
            builder: (context, state) => const EmailLoginScreen(),
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.search,
            builder: (context, state) => const SearchScreen(),
          ),
          GoRoute(
            path: AppRoutes.searchCategory,
            builder: (context, state) {
              final categoryId = state.pathParameters['id'] ?? '';
              final categoryName = state.uri.queryParameters['name'];
              return CategoryTracksScreen(
                categoryId: categoryId,
                categoryName: categoryName,
              );
            },
          ),
          GoRoute(
            path: AppRoutes.library,
            builder: (context, state) => const LibraryScreen(),
          ),
          GoRoute(
            path: AppRoutes.libraryPlaylists,
            builder: (context, state) => const PlaylistsScreen(),
          ),
          GoRoute(
            path: AppRoutes.libraryPlaylist,
            builder: (context, state) {
              final playlistId = state.pathParameters['id'] ?? '';
              final playlistName = state.uri.queryParameters['name'];
              return PlaylistTracksScreen(
                playlistId: playlistId,
                playlistName: playlistName,
              );
            },
          ),
          GoRoute(
            path: AppRoutes.libraryPodcasts,
            builder: (context, state) => const PodcastsScreen(),
          ),
          GoRoute(
            path: AppRoutes.libraryArtists,
            builder: (context, state) => const ArtistsScreen(),
          ),
          GoRoute(
            path: AppRoutes.libraryAlbums,
            builder: (context, state) => const AlbumsScreen(),
          ),
          GoRoute(
            path: AppRoutes.librarySongs,
            builder: (context, state) => const SongsScreen(),
          ),
          GoRoute(
            path: AppRoutes.profile,
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.player,
            builder: (context, state) {
              final track = state.extra is PlayerTrackData
                  ? state.extra as PlayerTrackData
                  : null;
              return PlayerScreen(track: track);
            },
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.account,
        builder: (context, state) => const AccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.subscription,
        builder: (context, state) => const SubscriptionScreen(),
      ),
      GoRoute(
        path: AppRoutes.playback,
        builder: (context, state) => const PlaybackSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.downloads,
        builder: (context, state) => const DownloadsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notificationDetail,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return NotificationDetailScreen(notificationId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) => const PrivacySecurityScreen(),
      ),
      GoRoute(
        path: AppRoutes.help,
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: AppRoutes.supportChat,
        builder: (context, state) => const SupportChatScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutScreen(),
      ),
      GoRoute(
        path: AppRoutes.aboutTermsConditions,
        builder: (context, state) => const TermsConditionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.aboutPrivacyPolicy,
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: AppRoutes.activity,
        builder: (context, state) => const ActivityScreen(),
      ),
      GoRoute(
        path: AppRoutes.planUpgrade,
        builder: (context, state) => const PlanUpgradeScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Route not found: ${state.uri}'),
      ),
    ),
  );
});
