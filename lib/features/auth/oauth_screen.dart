import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import 'presentation/auth_providers.dart';

class OAuthScreen extends ConsumerStatefulWidget {
  const OAuthScreen({super.key});

  @override
  ConsumerState<OAuthScreen> createState() => _OAuthScreenState();
}

class _OAuthScreenState extends ConsumerState<OAuthScreen> {
  bool _appleLoading = false;

  Future<void> _handleAppleAuth() async {
    if (_appleLoading) {
      return;
    }

    if (kIsWeb || !Platform.isIOS) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Apple Sign-In is only available on iOS right now.'),
        ),
      );
      return;
    }

    setState(() => _appleLoading = true);
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      ).timeout(const Duration(seconds: 30));

      final identityToken = credential.identityToken?.trim();
      if (identityToken == null || identityToken.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Apple sign-in returned no identity token.'),
          ),
        );
        return;
      }

      final ok =
          await ref.read(authControllerProvider.notifier).loginWithAppleToken(
                identityToken: identityToken,
                authorizationCode: credential.authorizationCode,
                email: credential.email,
                givenName: credential.givenName,
                familyName: credential.familyName,
                userIdentifier: credential.userIdentifier,
              );
      if (!mounted) return;
      if (ok) {
        context.go(AppRoutes.home);
        return;
      }
      final error = ref.read(authControllerProvider).error ??
          'Unable to sign in with Apple. Please try again.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    } on SignInWithAppleAuthorizationException catch (err) {
      if (!mounted ||
          err.code == AuthorizationErrorCode.canceled ||
          err.code == AuthorizationErrorCode.unknown) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to sign in with Apple. Please try again.'),
        ),
      );
    } on TimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Apple Sign-In timed out.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to sign in with Apple. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _appleLoading = false);
      }
    }
  }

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
                            const Icon(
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
                            if (!kIsWeb && Platform.isIOS)
                              _ProviderButton(
                                label: _appleLoading
                                    ? 'Connecting Apple...'
                                    : 'Sign in with Apple',
                                icon: Icons.apple_rounded,
                                onPressed:
                                    _appleLoading ? null : _handleAppleAuth,
                              )
                            else
                              Text(
                                'Apple Sign-In is available on iPhone.',
                                style: AppTextStyles.subtitle.copyWith(
                                  fontSize: 13,
                                ),
                                textAlign: TextAlign.center,
                              ),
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
