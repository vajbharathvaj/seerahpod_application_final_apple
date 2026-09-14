import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/audio/audio_providers.dart';
import 'core/audio/playback_activity_bus.dart';
import 'core/audio/seerah_audio_handler.dart';
import 'core/offline/offline_downloads_controller.dart';
import 'core/paywall/paywall_utils.dart';
import 'core/paywall/subscription_status_utils.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/notifications_service.dart';
import 'core/utils/permission_utils.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/profile/presentation/playback_settings_providers.dart';
import 'features/profile/presentation/subscription_billing_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {}

  await NotificationsService.init();

  final audioHandler = await AudioService.init(
    builder: () => SeerahAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.seerahpod.audio',
      androidNotificationChannelName: 'Seerah Pod Playback',
      androidNotificationChannelDescription: 'Media playback controls',
      androidNotificationIcon: 'drawable/notilogo',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const App(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await PermissionUtils.requestNotificationsIfNeeded();
  });
}

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  String? _lastSyncedAccessToken;
  StreamSubscription<String>? _trackStartSubscription;
  bool _planUpgradeInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _trackStartSubscription = PlaybackActivityBus.instance.trackStartedStream
        .listen((trackId) => unawaited(_onTrackStarted(trackId)));
  }

  @override
  void dispose() {
    _trackStartSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _onTrackStarted(String _) async {
    if (!mounted || _planUpgradeInFlight) {
      return;
    }
    final localBilling = ref.read(subscriptionBillingControllerProvider);
    if (localBilling.hasActiveEntitlement) {
      return;
    }
    final authState = ref.read(authControllerProvider);
    final accessToken = authState.accessToken;
    if (!authState.isAuthenticated ||
        accessToken == null ||
        accessToken.isEmpty) {
      return;
    }

    try {
      final payload = await ref.read(authApiProvider).getSubscriptionStatus(
            accessToken: accessToken,
          );
      final isActive = subscriptionStatusIsActive(payload);
      final isLocked = subscriptionStatusIsPaywallLocked(payload);
      if (isActive || !isLocked) {
        return;
      }
    } catch (_) {
      return;
    }

    _planUpgradeInFlight = true;
    await ref.read(audioHandlerProvider).pause();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _planUpgradeInFlight = false;
        return;
      }
      final router = ref.read(appRouterProvider);
      try {
        await pushPaywallUpgradeRoute(router);
      } finally {
        _planUpgradeInFlight = false;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final authState = ref.read(authControllerProvider);
      final token = authState.accessToken;
      if (authState.isAuthenticated && token != null && token.isNotEmpty) {
        unawaited(
          ref
              .read(subscriptionBillingControllerProvider.notifier)
              .refresh(showLoading: false),
        );
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final handler = ref.read(audioHandlerProvider);
      final settings = ref.read(playbackSettingsControllerProvider).settings;
      // iOS owns background playback through AVAudioSession and the `audio`
      // background mode. Pausing from a Flutter lifecycle callback races the
      // Home-button transition and can stop an otherwise valid audio session.
      if (!Platform.isIOS && !settings.backgroundPlayEnabled) {
        unawaited(handler.pause());
      }
      unawaited(handler.customAction(SeerahAudioHandler.actionFlushProgress));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(offlineDownloadsControllerProvider);

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      final token = next.accessToken;
      if (next.isAuthenticated && token != null && token.isNotEmpty) {
        if (_lastSyncedAccessToken != token) {
          _lastSyncedAccessToken = token;
          unawaited(
            ref
                .read(playbackSettingsControllerProvider.notifier)
                .syncFromBackend(accessToken: token),
          );
          unawaited(
            ref
                .read(subscriptionBillingControllerProvider.notifier)
                .refresh(showLoading: false, forceGoogleRefresh: true),
          );
        }
      } else if (!next.isAuthenticated && _lastSyncedAccessToken != null) {
        _lastSyncedAccessToken = null;
        unawaited(ref
            .read(playbackSettingsControllerProvider.notifier)
            .resetToDefaults());
        _planUpgradeInFlight = false;
      }
    });

    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}
