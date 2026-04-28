class AuthUser {
  final String id;
  final String email;
  final String username;
  final bool hasPassword;
  final bool hasTwoFactorEnabled;
  final String role;
  final String status;
  final String authProvider;
  final bool isEmailVerified;

  const AuthUser({
    required this.id,
    required this.email,
    required this.username,
    required this.hasPassword,
    required this.hasTwoFactorEnabled,
    required this.role,
    required this.status,
    required this.authProvider,
    required this.isEmailVerified,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      hasPassword: json['has_password'] == true,
      hasTwoFactorEnabled: json['has_2fa_enabled'] == true,
      role: (json['role'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      authProvider: (json['auth_provider'] ?? '').toString(),
      isEmailVerified: json['is_email_verified'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'email': email,
      'username': username,
      'has_password': hasPassword,
      'has_2fa_enabled': hasTwoFactorEnabled,
      'role': role,
      'status': status,
      'auth_provider': authProvider,
      'is_email_verified': isEmailVerified,
    };
  }

  String get displayName {
    final trimmed = username.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    final emailPart = email.split('@').first.trim();
    if (emailPart.isNotEmpty) {
      return emailPart;
    }
    return 'User';
  }
}

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final AuthUser user;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: (json['access_token'] ?? '').toString(),
      refreshToken: (json['refresh_token'] ?? '').toString(),
      user: AuthUser.fromJson(
          (json['user'] as Map?)?.cast<String, dynamic>() ?? const {}),
    );
  }
}

class AuthLoginResult {
  final bool mfaRequired;
  final String? mfaToken;
  final String? mfaDelivery;
  final String? mfaEmail;
  final AuthSession? session;
  final AuthUser? user;

  const AuthLoginResult({
    required this.mfaRequired,
    this.mfaToken,
    this.mfaDelivery,
    this.mfaEmail,
    this.session,
    this.user,
  });
}
