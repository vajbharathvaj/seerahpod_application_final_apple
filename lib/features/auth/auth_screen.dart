import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/routing/app_routes.dart';
import 'presentation/auth_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _appleLoading = false;

  Future<void> _signInWithApple() async {
    if (_appleLoading || kIsWeb || !Platform.isIOS) return;
    setState(() => _appleLoading = true);
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      ).timeout(const Duration(seconds: 30));
      final token = credential.identityToken?.trim();
      if (token == null || token.isEmpty) throw StateError('Missing token');
      final ok =
          await ref.read(authControllerProvider.notifier).loginWithAppleToken(
                identityToken: token,
                authorizationCode: credential.authorizationCode,
                email: credential.email,
                givenName: credential.givenName,
                familyName: credential.familyName,
                userIdentifier: credential.userIdentifier,
              );
      if (!mounted) return;
      if (ok) {
        context.go(AppRoutes.home);
      } else {
        final message = ref.read(authControllerProvider).error ??
            'Unable to sign in with Apple. Please try again.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } on SignInWithAppleAuthorizationException catch (error) {
      if (mounted && error.code != AuthorizationErrorCode.canceled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to sign in with Apple.')),
        );
      }
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Apple Sign-In timed out.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to sign in with Apple.')),
        );
      }
    } finally {
      if (mounted) setState(() => _appleLoading = false);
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
              top: -140,
              left: -80,
              child: _Glow(
                color: AppColors.glowGreen.withOpacity(0.10),
                size: 260,
              ),
            ),
            Positioned(
              bottom: -160,
              right: -120,
              child: _Glow(
                color: AppColors.glowGreen.withOpacity(0.08),
                size: 320,
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.center,
                      radius: 1.1,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.65),
                      ],
                      stops: const [0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 250,
                            height: 250,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.glowGreen.withOpacity(0.22),
                                  AppColors.glowGreen.withOpacity(0.0),
                                ],
                              ),
                            ),
                          ),
                          SvgPicture.asset(
                            'assets/images/logo-streaming.svg',
                            width: 200,
                            height: 200,
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'Welcome to Seerah Pod',
                        style: AppTextStyles.brandTitle.copyWith(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Music & podcasts, beautifully tuned',
                        style: AppTextStyles.subtitle.copyWith(
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 36),
                      _PrimaryButton(
                        label: 'Continue with Email',
                        onPressed: () {
                          context.push(AppRoutes.emailLogin);
                        },
                      ),
                      const SizedBox(height: 14),
                      _SecondaryButton(
                        label: _appleLoading
                            ? 'Connecting to Apple...'
                            : 'Sign in with Apple',
                        icon: Icons.apple_rounded,
                        onPressed:
                            _appleLoading ? null : _signInWithApple,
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

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _PrimaryButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandGreen,
          foregroundColor: Colors.black,
          shape: const StadiumBorder(),
          elevation: 6,
          shadowColor: AppColors.brandGreen.withOpacity(0.35),
        ),
        child: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  const _SecondaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, color: Colors.white),
        label: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(
            color: AppColors.textSecondary.withOpacity(0.35),
          ),
          backgroundColor: Colors.white.withOpacity(0.04),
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
