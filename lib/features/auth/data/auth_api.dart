import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import 'auth_models.dart';

class AuthApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  final String? detail;
  final String? nextAction;

  const AuthApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.detail,
    this.nextAction,
  });

  @override
  String toString() => message;
}

class AuthApi {
  String? _resolvedBaseUrl;

  List<String> _candidateBaseUrls() {
    final values = <String>[];
    void add(String value) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty && !values.contains(trimmed)) {
        values.add(trimmed);
      }
    }

    add(AppConfig.apiBaseUrl);
    add('https://seerahpod.com');
    return values;
  }

  Future<String> _resolveBaseUrl() async {
    if (_resolvedBaseUrl != null && _resolvedBaseUrl!.isNotEmpty) {
      return _resolvedBaseUrl!;
    }

    for (final baseUrl in _candidateBaseUrls()) {
      try {
        final response = await http
            .get(Uri.parse('$baseUrl/api/health/'))
            .timeout(const Duration(seconds: 2));
        if (response.statusCode > 0 && response.statusCode < 500) {
          _resolvedBaseUrl = baseUrl;
          return baseUrl;
        }
      } catch (_) {}
    }

    _resolvedBaseUrl = AppConfig.apiBaseUrl;
    return _resolvedBaseUrl!;
  }

  Future<Map<String, dynamic>> _requestJson({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    String? accessToken,
    Map<String, String>? queryParameters,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }

    final baseUrl = await _resolveBaseUrl();
    var uri = Uri.parse('$baseUrl$path');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParameters);
    }

    late Future<http.Response> requestFuture;
    final encoded = body == null ? null : jsonEncode(body);
    if (method == 'POST') {
      requestFuture = http.post(uri, headers: headers, body: encoded);
    } else if (method == 'GET') {
      requestFuture = http.get(uri, headers: headers);
    } else if (method == 'PATCH') {
      requestFuture = http.patch(uri, headers: headers, body: encoded);
    } else {
      throw const AuthApiException('Unsupported HTTP method.');
    }

    http.Response response;
    try {
      response = await requestFuture.timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw AuthApiException('Request timed out to $baseUrl.');
    } on SocketException {
      throw AuthApiException(
        'Cannot reach backend at $baseUrl. Check API_BASE_URL and local backend availability.',
      );
    } catch (err) {
      throw AuthApiException('Network error: $err');
    }

    Map<String, dynamic> payload = const {};
    if (response.body.isNotEmpty) {
      try {
        payload = (jsonDecode(response.body) as Map).cast<String, dynamic>();
      } catch (_) {}
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return payload;
    }

    if (response.statusCode == 400 &&
        response.body.contains('Invalid HTTP_HOST header')) {
      throw AuthApiException(
        'Django blocked host $baseUrl. Add host to DJANGO_ALLOWED_HOSTS in backend .env.',
        statusCode: response.statusCode,
      );
    }

    final detail = (payload['detail'] ?? 'Request failed.').toString();
    final code = (payload['code'] ?? '').toString().trim();
    final nextAction = (payload['next_action'] ?? '').toString().trim();
    final codePrefix = code.isEmpty ? '' : '[$code] ';
    final actionSuffix =
        nextAction.isEmpty ? '' : ' (next_action: $nextAction)';
    throw AuthApiException(
      'HTTP ${response.statusCode}: $codePrefix$detail$actionSuffix',
      statusCode: response.statusCode,
      code: code.isEmpty ? null : code,
      detail: detail,
      nextAction: nextAction.isEmpty ? null : nextAction,
    );
  }

  Future<AuthSession> signup(
      {required String email, required String password}) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/signup/',
      body: {'email': email, 'password': password},
    );
    return AuthSession.fromJson(payload);
  }

  Future<AuthLoginResult> login(
      {required String email, required String password}) async {
    Future<Map<String, dynamic>> requestWith(Map<String, dynamic> body) {
      return _requestJson(
        method: 'POST',
        path: '/api/v1/auth/login/',
        body: body,
      );
    }

    Map<String, dynamic> payload;
    try {
      payload = await requestWith({'email': email, 'password': password});
    } on AuthApiException catch (err) {
      final canRetryWithUsername =
          err.statusCode == 400 || err.statusCode == 401;
      if (!canRetryWithUsername) {
        rethrow;
      }
      payload = await requestWith({'username': email, 'password': password});
    }

    final mfaToken = (payload['mfa_token'] ??
            payload['authentication_id'] ??
            payload['auth_id'] ??
            payload['authenticationId'] ??
            '')
        .toString();
    final mfaRequired = payload['mfa_required'] == true ||
        (mfaToken.isNotEmpty &&
            ((payload['access_token'] ?? '').toString().isEmpty));
    if (mfaRequired) {
      final user = AuthUser.fromJson(
          (payload['user'] as Map?)?.cast<String, dynamic>() ?? const {});
      return AuthLoginResult(
        mfaRequired: true,
        mfaToken: mfaToken,
        mfaDelivery:
            (payload['mfa_delivery'] ?? payload['delivery'] ?? '').toString(),
        mfaEmail: (payload['mfa_email'] ??
                payload['masked_email'] ??
                payload['email'] ??
                '')
            .toString(),
        user: user,
      );
    }
    return AuthLoginResult(
      mfaRequired: false,
      session: AuthSession.fromJson(payload),
    );
  }

  Future<AuthSession> loginWithGoogleToken({
    String? idToken,
    String? accessToken,
  }) async {
    final trimmedIdToken = (idToken ?? '').trim();
    final trimmedAccessToken = (accessToken ?? '').trim();
    if (trimmedIdToken.isEmpty && trimmedAccessToken.isEmpty) {
      throw const AuthApiException(
        'Google sign-in did not return an id_token or access_token.',
      );
    }

    final requestBody = <String, dynamic>{
      if (trimmedIdToken.isNotEmpty)
        'id_token': trimmedIdToken
      else if (trimmedAccessToken.isNotEmpty)
        'access_token': trimmedAccessToken,
    };

    debugPrint(
      'POST /api/v1/auth/google/ payload keys: ${requestBody.keys.join(", ")}',
    );

    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/google/',
      body: requestBody,
    );
    return AuthSession.fromJson(payload);
  }

  Future<AuthSession> loginWithAppleToken({
    required String identityToken,
    String? authorizationCode,
    String? email,
    String? givenName,
    String? familyName,
    String? userIdentifier,
  }) async {
    final trimmedIdentityToken = identityToken.trim();
    if (trimmedIdentityToken.isEmpty) {
      throw const AuthApiException(
        'Apple sign-in did not return an identity token.',
      );
    }

    final requestBody = <String, dynamic>{
      'id_token': trimmedIdentityToken,
      if ((authorizationCode ?? '').trim().isNotEmpty)
        'authorization_code': authorizationCode!.trim(),
      if ((email ?? '').trim().isNotEmpty) 'email': email!.trim(),
      if ((givenName ?? '').trim().isNotEmpty) 'given_name': givenName!.trim(),
      if ((familyName ?? '').trim().isNotEmpty)
        'family_name': familyName!.trim(),
      if ((userIdentifier ?? '').trim().isNotEmpty)
        'user_identifier': userIdentifier!.trim(),
    };

    debugPrint(
      'POST /api/v1/auth/apple/ payload keys: ${requestBody.keys.join(", ")}',
    );

    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/apple/',
      body: requestBody,
    );
    return AuthSession.fromJson(payload);
  }

  Future<String> getGoogleServerClientId() async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/google/config/',
    );
    return (payload['google_server_client_id'] ?? '').toString().trim();
  }

  Future<AuthSession> refresh({required String refreshToken}) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/refresh/',
      body: {'refresh_token': refreshToken},
    );
    return AuthSession.fromJson(payload);
  }

  Future<void> logout({required String accessToken}) async {
    await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/logout/',
      accessToken: accessToken,
    );
  }

  Future<Map<String, dynamic>> deleteAccount({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/account/delete/',
      accessToken: accessToken,
      body: const {'confirm': true},
    );
    return payload;
  }

  Future<AuthUser> me({required String accessToken}) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/me/',
      accessToken: accessToken,
    );
    return AuthUser.fromJson(
        (payload['user'] as Map?)?.cast<String, dynamic>() ?? const {});
  }

  Future<Map<String, dynamic>> verifyGoogleBilling({
    required String accessToken,
    required String purchaseToken,
    required String productId,
    String? basePlanId,
    required String packageName,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/billing/google/verify/',
      accessToken: accessToken,
      body: {
        'purchaseToken': purchaseToken,
        'productId': productId,
        'basePlanId': basePlanId,
        'packageName': packageName,
      },
    );
    return payload;
  }

  Future<Map<String, dynamic>> verifyAppleBilling({
    required String accessToken,
    required String signedTransactionInfo,
    required String productId,
    String? transactionId,
    String? source,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/billing/apple/verify/',
      accessToken: accessToken,
      body: {
        'signedTransactionInfo': signedTransactionInfo,
        'productId': productId,
        if ((transactionId ?? '').trim().isNotEmpty)
          'transactionId': transactionId!.trim(),
        if ((source ?? '').trim().isNotEmpty) 'source': source!.trim(),
      },
    );
    return payload;
  }

  Future<Map<String, dynamic>> getSubscriptionStatus({
    required String accessToken,
    bool forceGoogleRefresh = false,
    bool forceAppleRefresh = false,
  }) async {
    final queryParameters = <String, String>{
      if (forceGoogleRefresh) 'force_google_refresh': '1',
      if (forceAppleRefresh) 'force_apple_refresh': '1',
    };
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/subscription/status/',
      accessToken: accessToken,
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    return payload;
  }

  Future<AuthUser> updateProfile({
    required String accessToken,
    required String username,
  }) async {
    final payload = await _requestJson(
      method: 'PATCH',
      path: '/api/v1/auth/me/',
      accessToken: accessToken,
      body: {
        'username': username,
      },
    );
    return AuthUser.fromJson(
        (payload['user'] as Map?)?.cast<String, dynamic>() ?? const {});
  }

  Future<AuthSession> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/password/change/',
      accessToken: accessToken,
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      },
    );
    return AuthSession.fromJson(payload);
  }

  Future<AuthSession> setPassword({
    required String accessToken,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/password/set/',
      accessToken: accessToken,
      body: {
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      },
    );
    return AuthSession.fromJson(payload);
  }

  Future<Map<String, dynamic>> forgotPassword({
    required String email,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/password/forgot/',
      body: {
        'email': email,
      },
    );
    return payload;
  }

  Future<Map<String, dynamic>> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/password/reset/confirm/',
      body: {
        'email': email,
        'code': code,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      },
    );
    return payload;
  }

  Future<AuthSession> verifyLogin2fa({
    required String mfaToken,
    required String code,
  }) async {
    Future<Map<String, dynamic>> requestWith(Map<String, dynamic> body) {
      return _requestJson(
        method: 'POST',
        path: '/api/v1/auth/login/2fa/verify/',
        body: body,
      );
    }

    Map<String, dynamic> payload;
    try {
      payload = await requestWith({
        'mfa_token': mfaToken,
        'code': code,
      });
    } on AuthApiException catch (err) {
      final canRetryWithAuthenticationId =
          err.statusCode == 400 || err.statusCode == 401;
      if (!canRetryWithAuthenticationId) {
        rethrow;
      }
      payload = await requestWith({
        'authentication_id': mfaToken,
        'code': code,
      });
    }
    return AuthSession.fromJson(payload);
  }

  Future<Map<String, dynamic>> setupTwoFactorTotp({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/2fa/totp/setup/',
      accessToken: accessToken,
    );
    return (payload['setup'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<Map<String, dynamic>> verifyTwoFactorTotp({
    required String accessToken,
    required String code,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/2fa/totp/verify/',
      accessToken: accessToken,
      body: {'code': code},
    );
    final backupCodes = ((payload['backup_codes'] as List?) ?? const [])
        .map((value) => value.toString())
        .toList(growable: false);
    return {
      'session': AuthSession.fromJson(payload),
      'backup_codes': backupCodes,
    };
  }

  Future<AuthSession> disableTwoFactorTotp({
    required String accessToken,
    required String currentPassword,
    required String code,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/2fa/totp/disable/',
      accessToken: accessToken,
      body: {
        'current_password': currentPassword,
        'code': code,
      },
    );
    return AuthSession.fromJson(payload);
  }

  Future<List<String>> regenerateTwoFactorBackupCodes({
    required String accessToken,
    required String currentPassword,
    required String code,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/2fa/backup-codes/regenerate/',
      accessToken: accessToken,
      body: {
        'current_password': currentPassword,
        'code': code,
      },
    );
    return ((payload['backup_codes'] as List?) ?? const [])
        .map((value) => value.toString())
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getUserSettings({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/settings/',
      accessToken: accessToken,
    );
    return (payload['settings'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<Map<String, dynamic>> updateUserSettings({
    required String accessToken,
    Map<String, dynamic>? patch,
  }) async {
    final payload = await _requestJson(
      method: 'PATCH',
      path: '/api/v1/auth/settings/',
      accessToken: accessToken,
      body: patch ?? const {},
    );
    return (payload['settings'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<Map<String, dynamic>> getUserNotifications({
    required String accessToken,
    int limit = 50,
    int offset = 0,
    bool unreadOnly = false,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/notifications/',
      accessToken: accessToken,
      queryParameters: {
        'limit': limit.toString(),
        'offset': offset.toString(),
        if (unreadOnly) 'unread_only': 'true',
      },
    );
    return payload;
  }

  Future<Map<String, dynamic>> getUserNotificationDetail({
    required String accessToken,
    required String notificationId,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/notifications/$notificationId/',
      accessToken: accessToken,
    );
    return (payload['notification'] as Map?)?.cast<String, dynamic>() ??
        const {};
  }

  Future<Map<String, dynamic>> getUserTrackLikeStatus({
    required String accessToken,
    required String trackId,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/tracks/$trackId/like/',
      accessToken: accessToken,
    );
    return payload;
  }

  Future<Map<String, dynamic>> setUserTrackLike({
    required String accessToken,
    required String trackId,
    required bool isLiked,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/tracks/$trackId/like/',
      accessToken: accessToken,
      body: {'is_liked': isLiked},
    );
    return payload;
  }

  Future<Map<String, dynamic>> openUserSupportTicket({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/support/tickets/open/',
      accessToken: accessToken,
    );
    return payload;
  }

  Future<Map<String, dynamic>> getActiveUserSupportTicket({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/support/tickets/me/active/',
      accessToken: accessToken,
    );
    return payload;
  }

  Future<Map<String, dynamic>> getUserSupportMessages({
    required String accessToken,
    required String ticketId,
    int limit = 30,
    int offset = 0,
    DateTime? before,
    DateTime? since,
  }) async {
    final query = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (before != null) {
      query['before'] = before.toUtc().toIso8601String();
    }
    if (since != null) {
      query['since'] = since.toUtc().toIso8601String();
    }
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/support/tickets/$ticketId/messages/',
      accessToken: accessToken,
      queryParameters: query,
    );
    return payload;
  }

  Future<Map<String, dynamic>> sendUserSupportMessage({
    required String accessToken,
    required String ticketId,
    required String message,
    String? clientMessageId,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/support/tickets/$ticketId/messages/',
      accessToken: accessToken,
      body: {
        'message': message,
        if (clientMessageId != null && clientMessageId.trim().isNotEmpty)
          'client_message_id': clientMessageId.trim(),
      },
    );
    return payload;
  }

  Future<Map<String, dynamic>> markUserSupportTicketRead({
    required String accessToken,
    required String ticketId,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/support/tickets/$ticketId/read/',
      accessToken: accessToken,
    );
    return payload;
  }

  Future<Map<String, dynamic>> getUserSupportSummary({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'GET',
      path: '/api/v1/auth/support/summary/',
      accessToken: accessToken,
    );
    return payload;
  }

  Future<Map<String, dynamic>> updateUserNotification({
    required String accessToken,
    required String notificationId,
    Map<String, dynamic>? patch,
  }) async {
    final payload = await _requestJson(
      method: 'PATCH',
      path: '/api/v1/auth/notifications/$notificationId/',
      accessToken: accessToken,
      body: patch ?? const {},
    );
    return (payload['notification'] as Map?)?.cast<String, dynamic>() ??
        const {};
  }

  Future<int> markAllUserNotificationsRead({
    required String accessToken,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/notifications/read-all/',
      accessToken: accessToken,
    );
    final updatedRaw = payload['updated_count'];
    if (updatedRaw is int) {
      return updatedRaw;
    }
    return int.tryParse((updatedRaw ?? '').toString()) ?? 0;
  }

  Future<int> revokeAllUserSessions({
    required String accessToken,
    bool keepCurrent = false,
  }) async {
    final payload = await _requestJson(
      method: 'POST',
      path: '/api/v1/auth/sessions/revoke-all/',
      accessToken: accessToken,
      body: {'keep_current': keepCurrent},
    );
    final revokedRaw = payload['revoked_count'];
    if (revokedRaw is int) {
      return revokedRaw;
    }
    return int.tryParse((revokedRaw ?? '').toString()) ?? 0;
  }
}
