import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_api.dart';
import '../data/auth_models.dart';
import '../data/auth_storage.dart';

const _invalidCredentialsMessage = 'Invalid credentials.';
const _invalidVerificationCodeMessage = 'Invalid verification code.';

String _friendlyLoginError(Object _) => _invalidCredentialsMessage;

String _friendlyMfaError(Object _) => _invalidVerificationCodeMessage;

class AuthState {
  final bool isLoading;
  final AuthUser? user;
  final String? accessToken;
  final String? refreshToken;
  final bool mfaRequired;
  final String? pendingMfaToken;
  final String? pendingMfaDelivery;
  final String? pendingMfaEmail;
  final String? error;

  const AuthState({
    required this.isLoading,
    this.user,
    this.accessToken,
    this.refreshToken,
    this.mfaRequired = false,
    this.pendingMfaToken,
    this.pendingMfaDelivery,
    this.pendingMfaEmail,
    this.error,
  });

  bool get isAuthenticated =>
      user != null && (accessToken?.isNotEmpty ?? false);

  AuthState copyWith({
    bool? isLoading,
    AuthUser? user,
    String? accessToken,
    String? refreshToken,
    bool? mfaRequired,
    String? pendingMfaToken,
    String? pendingMfaDelivery,
    String? pendingMfaEmail,
    String? error,
    bool clearError = false,
    bool clearUser = false,
    bool clearMfa = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      user: clearUser ? null : (user ?? this.user),
      accessToken: clearUser ? null : (accessToken ?? this.accessToken),
      refreshToken: clearUser ? null : (refreshToken ?? this.refreshToken),
      mfaRequired: clearMfa ? false : (mfaRequired ?? this.mfaRequired),
      pendingMfaToken:
          clearMfa ? null : (pendingMfaToken ?? this.pendingMfaToken),
      pendingMfaDelivery:
          clearMfa ? null : (pendingMfaDelivery ?? this.pendingMfaDelivery),
      pendingMfaEmail:
          clearMfa ? null : (pendingMfaEmail ?? this.pendingMfaEmail),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  final AuthApi _api;
  final AuthStorage _storage;

  AuthController(this._api, this._storage)
      : super(const AuthState(isLoading: false)) {
    _bootstrap();
  }

  Future<void> _persistSession(AuthSession session) async {
    await _storage.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _storage.saveUser(session.user);
  }

  Future<void> _persistUser(AuthUser user) async {
    await _storage.saveUser(user);
  }

  Future<void> _bootstrap() async {
    final accessToken = await _storage.getAccessToken();
    final refreshToken = await _storage.getRefreshToken();
    final cachedUser = await _storage.getCachedUser();
    if (accessToken == null || refreshToken == null) {
      return;
    }

    state = state.copyWith(
      isLoading: true,
      user: cachedUser,
      accessToken: accessToken,
      refreshToken: refreshToken,
      clearError: true,
    );
    try {
      final user = await _api.me(accessToken: accessToken);
      await _persistUser(user);
      state = state.copyWith(
        isLoading: false,
        user: user,
        accessToken: accessToken,
        refreshToken: refreshToken,
        clearMfa: true,
        clearError: true,
      );
    } catch (_) {
      if (cachedUser != null) {
        state = state.copyWith(
          isLoading: false,
          user: cachedUser,
          accessToken: accessToken,
          refreshToken: refreshToken,
          clearMfa: true,
          clearError: true,
        );
        return;
      }
      await _storage.clear();
      state = state.copyWith(
        isLoading: false,
        clearUser: true,
        clearMfa: true,
        clearError: true,
      );
    }
  }

  Future<bool> login({required String email, required String password}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _api.login(email: email, password: password);
      if (result.mfaRequired) {
        state = state.copyWith(
          isLoading: false,
          mfaRequired: true,
          pendingMfaToken: result.mfaToken,
          pendingMfaDelivery: result.mfaDelivery,
          pendingMfaEmail: result.mfaEmail,
          user: result.user,
          clearError: true,
        );
        return false;
      }
      final session = result.session;
      if (session == null) {
        state = state.copyWith(
          isLoading: false,
          error: _invalidCredentialsMessage,
        );
        return false;
      }
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        error: _friendlyLoginError(err),
      );
      return false;
    }
  }

  Future<bool> verifyLogin2fa({required String code}) async {
    final mfaToken = state.pendingMfaToken;
    if (mfaToken == null || mfaToken.isEmpty) {
      state = state.copyWith(error: 'Two-factor verification is not pending.');
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.verifyLogin2fa(mfaToken: mfaToken, code: code);
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        error: _friendlyMfaError(err),
      );
      return false;
    }
  }

  void cancelMfaChallenge() {
    state = state.copyWith(clearMfa: true, clearError: true);
  }

  Future<bool> signup({required String email, required String password}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.signup(email: email, password: password);
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<bool> loginWithGoogleToken({
    String? idToken,
    String? accessToken,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.loginWithGoogleToken(
        idToken: idToken,
        accessToken: accessToken,
      );
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        error: _friendlyLoginError(err),
      );
      return false;
    }
  }

  Future<bool> loginWithAppleToken({
    required String identityToken,
    String? authorizationCode,
    String? email,
    String? givenName,
    String? familyName,
    String? userIdentifier,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.loginWithAppleToken(
        identityToken: identityToken,
        authorizationCode: authorizationCode,
        email: email,
        givenName: givenName,
        familyName: familyName,
        userIdentifier: userIdentifier,
      );
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        error: _friendlyLoginError(err),
      );
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final accessToken = state.accessToken;
    if (accessToken != null && accessToken.isNotEmpty) {
      try {
        await _api.logout(accessToken: accessToken);
      } catch (_) {}
    }
    await _storage.clear();
    state = state.copyWith(
      isLoading: false,
      clearUser: true,
      clearMfa: true,
      clearError: true,
    );
  }

  Future<bool> deleteAccount() async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _api.deleteAccount(accessToken: accessToken);
      await _storage.clear();
      state = state.copyWith(
        isLoading: false,
        clearUser: true,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<bool> updateUsername({required String username}) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _api.updateProfile(
        accessToken: accessToken,
        username: username,
      );
      await _persistUser(user);
      state = state.copyWith(
        isLoading: false,
        user: user,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.changePassword(
        accessToken: accessToken,
        currentPassword: currentPassword,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      );
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<bool> setPassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.setPassword(
        accessToken: accessToken,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      );
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<Map<String, dynamic>?> setupTwoFactorTotp() async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return null;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final setup = await _api.setupTwoFactorTotp(accessToken: accessToken);
      state = state.copyWith(isLoading: false, clearError: true);
      return setup;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return null;
    }
  }

  Future<List<String>?> verifyTwoFactorTotp({required String code}) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return null;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final payload =
          await _api.verifyTwoFactorTotp(accessToken: accessToken, code: code);
      final session = payload['session'] as AuthSession;
      final backupCodes = (payload['backup_codes'] as List).cast<String>();
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return backupCodes;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return null;
    }
  }

  Future<bool> disableTwoFactorTotp({
    required String currentPassword,
    required String code,
  }) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final session = await _api.disableTwoFactorTotp(
        accessToken: accessToken,
        currentPassword: currentPassword,
        code: code,
      );
      await _persistSession(session);
      state = state.copyWith(
        isLoading: false,
        user: session.user,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        clearMfa: true,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return false;
    }
  }

  Future<List<String>?> regenerateTwoFactorBackupCodes({
    required String currentPassword,
    required String code,
  }) async {
    final accessToken = state.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      state = state.copyWith(error: 'Not authenticated.');
      return null;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final codes = await _api.regenerateTwoFactorBackupCodes(
        accessToken: accessToken,
        currentPassword: currentPassword,
        code: code,
      );
      state = state.copyWith(isLoading: false, clearError: true);
      return codes;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      return null;
    }
  }
}

final authApiProvider = Provider<AuthApi>((ref) => AuthApi());
final authStorageProvider = Provider<AuthStorage>((ref) => AuthStorage());
final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
      ref.read(authApiProvider), ref.read(authStorageProvider));
});
