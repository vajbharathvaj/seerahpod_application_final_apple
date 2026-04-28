import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import 'data/auth_api.dart';
import 'presentation/auth_providers.dart';

class EmailLoginScreen extends ConsumerStatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  ConsumerState<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends ConsumerState<EmailLoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _obscure = true;
  bool _isPasswordResetBusy = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email and password are required.')),
      );
      return;
    }

    final controller = ref.read(authControllerProvider.notifier);
    final ok = await controller.login(email: email, password: password);

    if (!mounted) return;
    if (ok) {
      context.go(AppRoutes.home);
      return;
    }
    final latest = ref.read(authControllerProvider);
    if (latest.mfaRequired && (latest.pendingMfaToken?.isNotEmpty ?? false)) {
      final payload = await showDialog<_MfaCodePayload>(
        context: context,
        builder: (dialogContext) => _MfaCodeDialog(
          maskedEmail: latest.pendingMfaEmail,
        ),
      );
      if (!mounted || payload == null) {
        ref.read(authControllerProvider.notifier).cancelMfaChallenge();
        return;
      }
      final verified = await ref
          .read(authControllerProvider.notifier)
          .verifyLogin2fa(code: payload.code);
      if (!mounted) return;
      if (verified) {
        context.go(AppRoutes.home);
        return;
      }
    }
    final error =
        ref.read(authControllerProvider).error ?? 'Authentication failed.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _onForgotPasswordPressed() async {
    if (_isPasswordResetBusy) {
      return;
    }

    setState(() => _isPasswordResetBusy = true);
    try {
      final api = ref.read(authApiProvider);
      final result = await showDialog<_PasswordResetResult>(
        context: context,
        builder: (dialogContext) => _PasswordResetDialog(
          initialEmail: _emailController.text.trim(),
          api: api,
        ),
      );
      if (!mounted || result == null) {
        return;
      }
      if (result.success) {
        _passwordController.clear();
      }
      await _showPasswordResetOutcomeDialog(result);
    } finally {
      if (mounted) {
        setState(() => _isPasswordResetBusy = false);
      }
    }
  }

  Future<void> _showPasswordResetOutcomeDialog(
      _PasswordResetResult result) async {
    final isSuccess = result.success;
    final accent = isSuccess ? AppColors.brandGreen : Colors.redAccent;
    final icon = isSuccess ? Icons.check_circle_rounded : Icons.error_rounded;
    final title =
        isSuccess ? 'Password Reset Successful' : 'Password Reset Failed';
    final buttonLabel = isSuccess ? 'Continue' : 'Try Again';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF111917),
                  const Color(0xFF0A100E),
                ],
              ),
              border: Border.all(color: accent.withOpacity(0.5)),
              boxShadow: [
                BoxShadow(
                  color: accent.withOpacity(0.22),
                  blurRadius: 24,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withOpacity(0.16),
                    border: Border.all(color: accent.withOpacity(0.45)),
                  ),
                  child: Icon(icon, color: accent, size: 36),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 20,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  result.message,
                  style: AppTextStyles.subtitle.copyWith(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.black,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(buttonLabel),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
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
                color: AppColors.glowGreen.withOpacity(0.08),
                size: 260,
              ),
            ),
            Positioned(
              bottom: -160,
              right: -120,
              child: _Glow(
                color: AppColors.glowGreen.withOpacity(0.06),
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
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AppColors.glowGreen.withOpacity(0.16),
                                  AppColors.glowGreen.withOpacity(0.0),
                                ],
                              ),
                            ),
                          ),
                          SvgPicture.asset(
                            'assets/images/logo-streaming.svg',
                            width: 56,
                            height: 56,
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'Continue with Email',
                        style: AppTextStyles.brandTitle.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Use your email',
                        style: AppTextStyles.subtitle.copyWith(fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      _InputField(
                        label: 'Email',
                        controller: _emailController,
                        focusNode: _emailFocus,
                        keyboardType: TextInputType.emailAddress,
                        hintText: 'you@email.com',
                      ),
                      const SizedBox(height: 16),
                      _InputField(
                        label: 'Password',
                        controller: _passwordController,
                        focusNode: _passwordFocus,
                        hintText: '********',
                        obscureText: _obscure,
                        suffix: IconButton(
                          onPressed: () {
                            setState(() => _obscure = !_obscure);
                          },
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary.withOpacity(0.9),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: authState.isLoading || _isPasswordResetBusy
                              ? null
                              : _onForgotPasswordPressed,
                          child: Text(
                            _isPasswordResetBusy
                                ? 'Processing...'
                                : 'Forgot password?',
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      _PrimaryButton(
                        label:
                            authState.isLoading ? 'Please wait...' : 'Continue',
                        onPressed: authState.isLoading ? null : _submit,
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

class _InputField extends StatelessWidget {
  final String label;
  final String hintText;
  final TextEditingController controller;
  final FocusNode focusNode;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffix;

  const _InputField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    this.keyboardType,
    this.obscureText = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, child) {
        final focused = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: focused
                  ? AppColors.glowGreen.withOpacity(0.55)
                  : AppColors.textSecondary.withOpacity(0.25),
            ),
            boxShadow: [
              if (focused)
                BoxShadow(
                  color: AppColors.glowGreen.withOpacity(0.25),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            obscureText: obscureText,
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
            cursorColor: AppColors.glowGreen,
            decoration: InputDecoration(
              labelText: label,
              labelStyle: AppTextStyles.subtitle.copyWith(fontSize: 12),
              hintText: hintText,
              hintStyle: AppTextStyles.subtitle.copyWith(fontSize: 12),
              border: InputBorder.none,
              suffixIcon: suffix,
            ),
          ),
        );
      },
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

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
          disabledBackgroundColor: AppColors.brandGreen.withOpacity(0.4),
          disabledForegroundColor: Colors.black.withOpacity(0.6),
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

class _PasswordResetResult {
  final bool success;
  final String message;

  const _PasswordResetResult({
    required this.success,
    required this.message,
  });
}

enum _PasswordResetStep {
  emailEntry,
  noUserFound,
  codeEntry,
}

class _PasswordResetDialog extends StatefulWidget {
  final String initialEmail;
  final AuthApi api;

  const _PasswordResetDialog({
    required this.initialEmail,
    required this.api,
  });

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  static const Duration _resendCooldown = Duration(minutes: 2);

  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  _PasswordResetStep _step = _PasswordResetStep.emailEntry;
  bool _isSubmitting = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  DateTime? _resendAvailableAt;
  Timer? _resendTimer;
  String? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _canResend {
    final availableAt = _resendAvailableAt;
    if (availableAt == null) {
      return true;
    }
    return !DateTime.now().isBefore(availableAt);
  }

  String get _resendLabel {
    final availableAt = _resendAvailableAt;
    if (availableAt == null || _canResend) {
      return 'Resend code';
    }
    final remaining = availableAt.difference(DateTime.now());
    final seconds = remaining.inSeconds.clamp(0, 3599);
    final minutesPart = (seconds ~/ 60).toString().padLeft(2, '0');
    final secondsPart = (seconds % 60).toString().padLeft(2, '0');
    return 'Resend in $minutesPart:$secondsPart';
  }

  void _startResendCooldown() {
    _resendAvailableAt = DateTime.now().add(_resendCooldown);
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }
      if (_canResend) {
        _resendTimer?.cancel();
      }
      setState(() {});
    });
  }

  String _friendlyError(Object err) {
    if (err is AuthApiException) {
      final code = (err.code ?? '').trim();
      if (code == 'invalid_or_expired_code') {
        return 'The code is invalid or expired. Request a new code and try again.';
      }
      final detail = (err.detail ?? '').trim();
      if (detail.isNotEmpty) {
        return detail;
      }
      return err.message;
    }
    return err.toString();
  }

  Future<void> _requestCode({bool isResend = false}) async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email address.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
      _info = null;
    });

    try {
      final response = await widget.api.forgotPassword(email: email);
      if (!mounted) return;
      setState(() {
        _step = _PasswordResetStep.codeEntry;
        _info = (response['message'] ??
                (isResend
                    ? 'A new 6-digit code has been sent to your email.'
                    : 'A 6-digit code has been sent to your email.'))
            .toString();
      });
      _startResendCooldown();
    } on AuthApiException catch (err) {
      if (!mounted) return;
      if (err.statusCode == 404 && (err.code ?? '') == 'user_not_found') {
        setState(() {
          _step = _PasswordResetStep.noUserFound;
          _error = null;
          _info = null;
        });
        return;
      }
      setState(() => _error = _friendlyError(err));
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = _friendlyError(err));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _submitReset() async {
    final code = _codeController.text.trim();
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (code.length != 6 || !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from your email.');
      return;
    }
    if (newPassword.isEmpty || confirmPassword.isEmpty) {
      setState(() => _error = 'Enter and confirm your new password.');
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() => _error = 'New password and confirm password must match.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final response = await widget.api.confirmPasswordReset(
        email: _emailController.text.trim(),
        code: code,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        _PasswordResetResult(
          success: true,
          message: (response['message'] ??
                  'Password reset successful. Please sign in with your new password.')
              .toString(),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      Navigator.of(context).pop(
        _PasswordResetResult(
          success: false,
          message: _friendlyError(err),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  InputDecoration _dialogInputDecoration({
    required String labelText,
    String? hintText,
    Widget? suffixIcon,
    String? counterText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      counterText: counterText,
      suffixIcon: suffixIcon,
      labelStyle: AppTextStyles.subtitle.copyWith(
        fontSize: 12,
        color: AppColors.textSecondary,
      ),
      hintStyle: AppTextStyles.subtitle.copyWith(
        fontSize: 12,
        color: AppColors.textSecondary.withOpacity(0.65),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide:
            BorderSide(color: AppColors.textSecondary.withOpacity(0.30)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.brandGreen.withOpacity(0.75)),
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.04),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  Widget _buildEmailEntry() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter your account email. We will send a 6-digit reset code.',
          style: AppTextStyles.subtitle.copyWith(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
          decoration: _dialogInputDecoration(
            labelText: 'Email',
            hintText: 'you@email.com',
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: AppTextStyles.subtitle.copyWith(
                color: Colors.redAccent,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNoUserFound() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.redAccent.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.redAccent.withOpacity(0.45)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.person_off_rounded,
                color: Colors.redAccent,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No user with such mail id.',
                  style: AppTextStyles.subtitle.copyWith(
                    color: Colors.redAccent,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCodeEntry() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_info != null && _info!.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: AppColors.brandGreen.withOpacity(0.10),
              border: Border.all(
                color: AppColors.brandGreen.withOpacity(0.35),
              ),
            ),
            child: Text(
              _info!,
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        TextField(
          controller: _codeController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
          decoration: _dialogInputDecoration(
            labelText: '6-digit code',
            hintText: '123456',
            counterText: '',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: (_isSubmitting || !_canResend)
                ? null
                : () {
                    _requestCode(isResend: true);
                  },
            child: Text(_resendLabel),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _newPasswordController,
          obscureText: _obscureNewPassword,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
          decoration: _dialogInputDecoration(
            labelText: 'New password',
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscureNewPassword = !_obscureNewPassword),
              icon: Icon(
                _obscureNewPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppColors.textSecondary.withOpacity(0.9),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _confirmPasswordController,
          obscureText: _obscureConfirmPassword,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
          decoration: _dialogInputDecoration(
            labelText: 'Confirm new password',
            suffixIcon: IconButton(
              onPressed: () => setState(
                  () => _obscureConfirmPassword = !_obscureConfirmPassword),
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppColors.textSecondary.withOpacity(0.9),
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: AppTextStyles.subtitle.copyWith(
                color: Colors.redAccent,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final emailStep = _step == _PasswordResetStep.emailEntry;
    final noUserStep = _step == _PasswordResetStep.noUserFound;

    final title = emailStep
        ? 'Forgot password'
        : noUserStep
            ? 'Account not found'
            : 'Enter reset code';
    final accent = noUserStep ? Colors.redAccent : AppColors.brandGreen;
    final icon = emailStep
        ? Icons.mark_email_unread_rounded
        : noUserStep
            ? Icons.person_off_rounded
            : Icons.lock_reset_rounded;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        width: 380,
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF111917),
              Color(0xFF0A100E),
            ],
          ),
          border: Border.all(color: accent.withOpacity(0.50)),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(0.22),
              blurRadius: 24,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withOpacity(0.16),
                      border: Border.all(color: accent.withOpacity(0.45)),
                    ),
                    child: Icon(icon, color: accent, size: 34),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 20,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: emailStep
                        ? _buildEmailEntry()
                        : noUserStep
                            ? _buildNoUserFound()
                            : _buildCodeEntry(),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : (noUserStep
                                ? () => setState(() =>
                                    _step = _PasswordResetStep.emailEntry)
                                : () => Navigator.of(context).pop()),
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: AppColors.textSecondary.withOpacity(0.35),
                          ),
                          foregroundColor: AppColors.textPrimary,
                        ),
                        child: Text(noUserStep ? 'Back' : 'Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSubmitting
                            ? null
                            : (emailStep
                                ? () {
                                    _requestCode();
                                  }
                                : noUserStep
                                    ? () => Navigator.of(context).pop()
                                    : () {
                                        _submitReset();
                                      }),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.black,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          _isSubmitting
                              ? 'Please wait...'
                              : emailStep
                                  ? 'Next'
                                  : noUserStep
                                      ? 'Close'
                                      : 'Reset Password',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (_isSubmitting)
              Positioned.fill(
                child: AbsorbPointer(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.36),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 10),
                          Text(
                            'Please wait...',
                            style: AppTextStyles.subtitle.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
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

class _MfaCodePayload {
  final String code;

  const _MfaCodePayload({required this.code});
}

class _MfaCodeDialog extends StatefulWidget {
  final String? maskedEmail;

  const _MfaCodeDialog({
    this.maskedEmail,
  });

  @override
  State<_MfaCodeDialog> createState() => _MfaCodeDialogState();
}

class _MfaCodeDialogState extends State<_MfaCodeDialog> {
  final _codeController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your verification code.');
      return;
    }
    Navigator.of(context).pop(_MfaCodePayload(code: code));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Two-factor verification'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.maskedEmail != null && widget.maskedEmail!.isNotEmpty
                  ? 'Enter the code sent to ${widget.maskedEmail}. You can also use a backup code.'
                  : 'Enter the code sent to your email. You can also use a backup code.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Verification code',
                hintText: '123456',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Verify'),
        ),
      ],
    );
  }
}
