import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/config/app_config.dart';
import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import 'presentation/google_web_sign_in_button.dart';
import 'presentation/auth_providers.dart';

class OAuthScreen extends ConsumerStatefulWidget {
  const OAuthScreen({super.key});

  @override
  ConsumerState<OAuthScreen> createState() => _OAuthScreenState();
}

class _OAuthScreenState extends ConsumerState<OAuthScreen> {
  GoogleSignIn? _googleSignIn;
  StreamSubscription<GoogleSignInAccount?>? _googleUserSubscription;
  bool _googleLoading = false;
  bool _googleInitializing = true;
  String? _googleInitError;
  bool _handlingGoogleAccount = false;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeGoogleSignIn());
  }

  @override
  void dispose() {
    _googleUserSubscription?.cancel();
    super.dispose();
  }

  Future<String> _resolveGoogleClientId() async {
    String clientId = AppConfig.googleServerClientId.trim();
    if (clientId.isNotEmpty) {
      return clientId;
    }
    return ref
        .read(authApiProvider)
        .getGoogleServerClientId()
        .timeout(const Duration(seconds: 12));
  }

  Future<void> _initializeGoogleSignIn() async {
    try {
      final clientId = (await _resolveGoogleClientId()).trim();
      if (clientId.isEmpty) {
        throw StateError('Google client ID is not configured on backend.');
      }

      final googleSignIn = GoogleSignIn(
        scopes: const ['email'],
        clientId: kIsWeb ? clientId : null,
        serverClientId: kIsWeb ? null : clientId,
      );

      await _googleUserSubscription?.cancel();
      _googleUserSubscription = googleSignIn.onCurrentUserChanged.listen((
        GoogleSignInAccount? account,
      ) {
        if (account != null) {
          unawaited(_completeGoogleLogin(account));
        }
      });

      _googleSignIn = googleSignIn;
      if (kIsWeb) {
        try {
          await googleSignIn.signInSilently();
        } catch (err) {
          debugPrint('Google signInSilently failed: $err');
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _googleInitializing = false;
        _googleInitError = null;
      });
    } catch (err) {
      if (!mounted) {
        return;
      }
      setState(() {
        _googleInitializing = false;
        _googleInitError = err.toString();
      });
    }
  }

  Future<void> _handleGoogleAuth() async {
    if (_googleLoading || _googleInitializing) {
      return;
    }
    final googleSignIn = _googleSignIn;
    if (googleSignIn == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _googleInitError ?? 'Google Sign-In is still initializing.',
          ),
        ),
      );
      return;
    }

    GoogleSignInAccount? account;
    try {
      // Force account picker instead of silently reusing stale cached account state.
      await googleSignIn.signOut();
    } catch (_) {}

    try {
      account =
          await googleSignIn.signIn().timeout(const Duration(seconds: 30));
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Google Sign-In failed: $err'),
        ),
      );
      return;
    }

    if (account == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Google sign-in was cancelled or is not configured for this app.'),
        ),
      );
      return;
    }

    await _completeGoogleLogin(account);
  }

  Future<void> _completeGoogleLogin(GoogleSignInAccount account) async {
    if (_handlingGoogleAccount) {
      return;
    }
    _handlingGoogleAccount = true;
    if (mounted) {
      setState(() => _googleLoading = true);
    }
    try {
      GoogleSignInAuthentication authentication;
      try {
        authentication =
            await account.authentication.timeout(const Duration(seconds: 20));
      } catch (err) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to read Google token: $err')),
        );
        return;
      }

      final idToken = authentication.idToken?.trim();
      final accessToken = authentication.accessToken?.trim();
      final hasIdToken = idToken != null && idToken.isNotEmpty;
      final hasAccessToken = accessToken != null && accessToken.isNotEmpty;

      debugPrint(
        'Google Sign-In tokens: '
        'idTokenPresent=$hasIdToken '
        'idTokenLength=${idToken?.length ?? 0} '
        'accessTokenPresent=$hasAccessToken '
        'accessTokenLength=${accessToken?.length ?? 0}',
      );

      if (kIsWeb && !hasIdToken) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Google web sign-in did not return an id_token. Check the web client ID and authorized JavaScript origins.',
            ),
          ),
        );
        return;
      }

      if (!hasIdToken && !hasAccessToken) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              kIsWeb
                  ? 'Google sign-in returned no id_token. Check the Google Web client ID configuration.'
                  : 'Google sign-in returned no tokens. Check the Google client configuration.',
            ),
          ),
        );
        return;
      }

      final ok = await ref
          .read(authControllerProvider.notifier)
          .loginWithGoogleToken(
            idToken: hasIdToken ? idToken : null,
            accessToken: kIsWeb ? null : (hasAccessToken ? accessToken : null),
          );
      if (!mounted) return;
      if (ok) {
        context.go(AppRoutes.home);
        return;
      }
      final error =
          ref.read(authControllerProvider).error ?? 'Google OAuth failed.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    } finally {
      _handlingGoogleAccount = false;
      if (mounted) {
        setState(() => _googleLoading = false);
      }
    }
  }

  // Apple sign-in is intentionally hidden for now.
  // void _handleAppleAuth() {
  //   ScaffoldMessenger.of(context).showSnackBar(
  //     const SnackBar(content: Text('Apple OAuth is not configured yet.')),
  //   );
  // }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.backgroundTop,
              AppColors.backgroundMid,
              AppColors.backgroundBottom,
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -120,
              left: -60,
              child: _Glow(
                color: AppColors.glowGreen.withOpacity(0.08),
                size: 240,
              ),
            ),
            Positioned(
              bottom: -180,
              right: -120,
              child: _Glow(
                color: AppColors.glowGreen.withOpacity(0.08),
                size: 320,
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: AppColors.textSecondary.withOpacity(0.24),
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.security_rounded,
                              size: 42,
                              color: AppColors.brandGreen,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'OAuth Sign In',
                              style: AppTextStyles.brandTitle.copyWith(
                                fontSize: 28,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Continue securely with your provider.',
                              style:
                                  AppTextStyles.subtitle.copyWith(fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 18),
                            if (kIsWeb)
                              _GoogleWebButtonSection(
                                isInitializing: _googleInitializing,
                                isLoading: _googleLoading,
                                initError: _googleInitError,
                              )
                            else
                              _ProviderButton(
                                label: _googleLoading
                                    ? 'Connecting Google...'
                                    : 'Continue with Google',
                                icon: Icons.g_mobiledata_rounded,
                                onPressed:
                                    _googleLoading ? null : _handleGoogleAuth,
                              ),
                            // const SizedBox(height: 12),
                            // _ProviderButton(
                            //   label: 'Continue with Apple',
                            //   icon: Icons.apple_rounded,
                            //   onPressed: _handleAppleAuth,
                            // ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoogleWebButtonSection extends StatelessWidget {
  final bool isInitializing;
  final bool isLoading;
  final String? initError;

  const _GoogleWebButtonSection({
    required this.isInitializing,
    required this.isLoading,
    required this.initError,
  });

  @override
  Widget build(BuildContext context) {
    final googleButton = buildGoogleWebSignInButton();

    if (isInitializing) {
      return const SizedBox(
        width: double.infinity,
        height: 52,
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (initError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.textSecondary.withOpacity(0.24),
          ),
        ),
        child: Text(
          initError!,
          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          textAlign: TextAlign.center,
        ),
      );
    }

    if (googleButton == null) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: Center(child: googleButton),
        ),
        if (isLoading) ...[
          const SizedBox(height: 10),
          Text(
            'Finishing Google sign-in...',
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

class _ProviderButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  const _ProviderButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white, size: 28),
        label: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(0.06),
          foregroundColor: AppColors.textPrimary,
          disabledBackgroundColor: Colors.white.withOpacity(0.05),
          disabledForegroundColor: AppColors.textSecondary.withOpacity(0.8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
            side: BorderSide(
              color: AppColors.textSecondary.withOpacity(0.28),
            ),
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final Color color;
  final double size;

  const _Glow({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withOpacity(0.0),
          ],
        ),
      ),
    );
  }
}
