import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';

class PrivacySecurityState {
  final bool isLoading;
  final bool isLoaded;
  final bool analyticsEnabled;
  final bool personalizationEnabled;
  final String? error;

  const PrivacySecurityState({
    required this.isLoading,
    required this.isLoaded,
    required this.analyticsEnabled,
    required this.personalizationEnabled,
    this.error,
  });

  factory PrivacySecurityState.initial() {
    return const PrivacySecurityState(
      isLoading: false,
      isLoaded: false,
      analyticsEnabled: true,
      personalizationEnabled: true,
    );
  }

  PrivacySecurityState copyWith({
    bool? isLoading,
    bool? isLoaded,
    bool? analyticsEnabled,
    bool? personalizationEnabled,
    String? error,
    bool clearError = false,
  }) {
    return PrivacySecurityState(
      isLoading: isLoading ?? this.isLoading,
      isLoaded: isLoaded ?? this.isLoaded,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      personalizationEnabled:
          personalizationEnabled ?? this.personalizationEnabled,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class PrivacySecurityController extends StateNotifier<PrivacySecurityState> {
  final Ref _ref;

  PrivacySecurityController(this._ref) : super(PrivacySecurityState.initial());

  String? _accessTokenOrNull() {
    final token = _ref.read(authControllerProvider).accessToken;
    if (token == null || token.trim().isEmpty) {
      return null;
    }
    return token.trim();
  }

  static bool _toBool(dynamic value, bool fallback) {
    if (value is bool) {
      return value;
    }
    final raw = (value ?? '').toString().trim().toLowerCase();
    if (raw == 'true' || raw == '1' || raw == 'yes' || raw == 'on') {
      return true;
    }
    if (raw == 'false' || raw == '0' || raw == 'no' || raw == 'off') {
      return false;
    }
    return fallback;
  }

  Future<void> syncFromBackend() async {
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final settings =
          await _ref.read(authApiProvider).getUserSettings(accessToken: token);
      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        analyticsEnabled: _toBool(settings['analytics_enabled'], true),
        personalizationEnabled:
            _toBool(settings['personalization_enabled'], true),
        clearError: true,
      );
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

    final optimisticAnalytics = patch.containsKey('analytics_enabled')
        ? patch['analytics_enabled'] == true
        : state.analyticsEnabled;
    final optimisticPersonalization =
        patch.containsKey('personalization_enabled')
            ? patch['personalization_enabled'] == true
            : state.personalizationEnabled;

    state = state.copyWith(
      isLoading: true,
      analyticsEnabled: optimisticAnalytics,
      personalizationEnabled: optimisticPersonalization,
      clearError: true,
    );
    try {
      final settings = await _ref.read(authApiProvider).updateUserSettings(
            accessToken: token,
            patch: patch,
          );
      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        analyticsEnabled:
            _toBool(settings['analytics_enabled'], optimisticAnalytics),
        personalizationEnabled: _toBool(
            settings['personalization_enabled'], optimisticPersonalization),
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        analyticsEnabled: optimisticAnalytics,
        personalizationEnabled: optimisticPersonalization,
        error: err.toString(),
      );
      return false;
    }
  }

  Future<bool> updateAnalyticsEnabled(bool enabled) {
    return _updatePatch({'analytics_enabled': enabled});
  }

  Future<bool> updatePersonalizationEnabled(bool enabled) {
    return _updatePatch({'personalization_enabled': enabled});
  }
}

final privacySecurityControllerProvider =
    StateNotifierProvider<PrivacySecurityController, PrivacySecurityState>(
        (ref) {
  return PrivacySecurityController(ref);
});
