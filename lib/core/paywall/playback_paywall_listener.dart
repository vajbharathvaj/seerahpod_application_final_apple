import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/audio_providers.dart';
import 'playback_gate.dart';

/// Covers both the mini player and Now Playing, including automatic advances.
class PlaybackPaywallListener extends ConsumerStatefulWidget {
  final Widget child;

  const PlaybackPaywallListener({super.key, required this.child});

  @override
  ConsumerState<PlaybackPaywallListener> createState() =>
      _PlaybackPaywallListenerState();
}

class _PlaybackPaywallListenerState
    extends ConsumerState<PlaybackPaywallListener> with WidgetsBindingObserver {
  StreamSubscription<MediaItem?>? _mediaSubscription;
  StreamSubscription<PlaybackState>? _playbackSubscription;
  String? _shownTrack;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final handler = ref.read(audioHandlerProvider);
    _mediaSubscription = handler.mediaItem.listen((_) => _scheduleCheck());
    _playbackSubscription =
        handler.playbackState.listen((_) => _scheduleCheck());
    _scheduleCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleCheck();
  }

  void _scheduleCheck() {
    if (!mounted || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _checkPlayback();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _checkPlayback() {
    final handler = ref.read(audioHandlerProvider);
    final item = handler.mediaItem.value;
    if (!isPremiumTeaser(item)) {
      _shownTrack = null;
      return;
    }
    // Direct row taps already own their popup and standalone preview.
    if (item!.extras?['source'] == 'paywall') return;
    final state = handler.playbackState.value;
    if (!state.playing || state.processingState != AudioProcessingState.ready) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final key = '${item.extras?['trackId'] ?? item.id}:${state.queueIndex}';
    if (_shownTrack == key || ref.read(premiumTrackDialogOpenProvider)) return;
    _shownTrack = key;
    unawaited(showQueuedPremiumTrackDialog(context, ref, item));
  }

  @override
  void dispose() {
    _mediaSubscription?.cancel();
    _playbackSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
