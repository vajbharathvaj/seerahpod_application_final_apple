import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/audio_providers.dart';
import '../../../core/audio/seerah_audio_handler.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/playback_settings_model.dart';

class PlaybackSettingsState {
  final bool isLoading;
  final bool isLoaded;
  final PlaybackSettings settings;
  final String? error;

  const PlaybackSettingsState({
    required this.isLoading,
    required this.isLoaded,
    required this.settings,
    this.error,
  });

  factory PlaybackSettingsState.initial() {
    return PlaybackSettingsState(
      isLoading: false,
      isLoaded: false,
      settings: PlaybackSettings.defaults(),
    );
  }

  PlaybackSettingsState copyWith({
    bool? isLoading,
    bool? isLoaded,
    PlaybackSettings? settings,
    String? error,
    bool clearError = false,
  }) {
    return PlaybackSettingsState(
      isLoading: isLoading ?? this.isLoading,
      isLoaded: isLoaded ?? this.isLoaded,
      settings: settings ?? this.settings,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class PlaybackSettingsController extends StateNotifier<PlaybackSettingsState> {
  final Ref _ref;

  PlaybackSettingsController(this._ref)
      : super(PlaybackSettingsState.initial());

  String? _accessTokenOrNull() {
    final token = _ref.read(authControllerProvider).accessToken;
    if (token == null || token.trim().isEmpty) {
      return null;
    }
    return token.trim();
  }

  Future<void> _applyToAudioHandler(PlaybackSettings settings) async {
    try {
      final handler = _ref.read(audioHandlerProvider);
      await handler.customAction(
        SeerahAudioHandler.actionApplyPlaybackSettings,
        {
          'playbackSpeed': settings.playbackSpeed,
          'autoPlayNext': settings.autoPlayNext,
          'backgroundPlayEnabled': settings.backgroundPlayEnabled,
        },
      );
    } catch (_) {}
  }

  Future<void> syncFromBackend({String? accessToken}) async {
    final token = (accessToken ?? _accessTokenOrNull() ?? '').trim();
    if (token.isEmpty) {
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final settingsJson =
          await _ref.read(authApiProvider).getUserSettings(accessToken: token);
      final settings = PlaybackSettings.fromJson(settingsJson);
      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        settings: settings,
        clearError: true,
      );
      await _applyToAudioHandler(settings);
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
    }
  }

  Future<bool> _updatePatch(Map<String, dynamic> patch) async {
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }

    PlaybackSettings optimistic = state.settings;
    if (patch.containsKey('playback_speed')) {
      optimistic = optimistic.copyWith(
        playbackSpeed:
            (patch['playback_speed'] as num).toDouble().clamp(0.25, 2.0),
      );
    }
    if (patch.containsKey('auto_play_next')) {
      optimistic =
          optimistic.copyWith(autoPlayNext: patch['auto_play_next'] == true);
    }
    if (patch.containsKey('download_over_wifi_only')) {
      optimistic = optimistic.copyWith(
          downloadOverWifiOnly: patch['download_over_wifi_only'] == true);
    }
    if (patch.containsKey('background_play_enabled')) {
      optimistic = optimistic.copyWith(
          backgroundPlayEnabled: patch['background_play_enabled'] == true);
    }

    state =
        state.copyWith(isLoading: true, settings: optimistic, clearError: true);
    await _applyToAudioHandler(optimistic);

    try {
      final settingsJson = await _ref.read(authApiProvider).updateUserSettings(
            accessToken: token,
            patch: patch,
          );
      final saved = PlaybackSettings.fromJson(settingsJson);
      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        settings: saved,
        clearError: true,
      );
      await _applyToAudioHandler(saved);
      return true;
    } catch (err) {
      // Keep optimistic settings applied locally so playback speed/behavior
      // remains accurate even if backend sync temporarily fails.
      state = state.copyWith(
        isLoading: false,
        settings: optimistic,
        error: err.toString(),
      );
      return false;
    }
  }

  Future<bool> updatePlaybackSpeed(double speed) {
    return _updatePatch({'playback_speed': speed.clamp(0.25, 2.0)});
  }

  Future<bool> updateAutoPlayNext(bool value) {
    return _updatePatch({'auto_play_next': value});
  }

  Future<bool> updateDownloadOverWifiOnly(bool value) {
    return _updatePatch({'download_over_wifi_only': value});
  }

  Future<bool> updateBackgroundPlayEnabled(bool value) {
    return _updatePatch({'background_play_enabled': value});
  }

  Future<void> resetToDefaults() async {
    state = PlaybackSettingsState.initial();
    await _applyToAudioHandler(state.settings);
  }
}

final playbackSettingsControllerProvider =
    StateNotifierProvider<PlaybackSettingsController, PlaybackSettingsState>(
        (ref) {
  return PlaybackSettingsController(ref);
});
