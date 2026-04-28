import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../auth/presentation/auth_providers.dart';

class PrivacySecurityScreen extends ConsumerStatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  ConsumerState<PrivacySecurityScreen> createState() =>
      _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends ConsumerState<PrivacySecurityScreen> {
  Future<void> _showBackupCodesDialog(List<String> codes) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backup codes'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Save these one-time codes. Each code can be used once if email verification is unavailable.',
              ),
              const SizedBox(height: 12),
              ...codes.map((code) => Text(code)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _setupTwoFactor() async {
    if (!mounted) return;
    final setup =
        await ref.read(authControllerProvider.notifier).setupTwoFactorTotp();
    if (!mounted || setup == null) {
      return;
    }
    final payload = await showDialog<_TwoFactorVerifyPayload>(
      context: context,
      builder: (dialogContext) => _TwoFactorSetupDialog(
        email: (setup['email'] ?? '').toString(),
        message: (setup['message'] ?? '').toString(),
      ),
    );
    if (!mounted || payload == null) {
      return;
    }
    final backupCodes = await ref
        .read(authControllerProvider.notifier)
        .verifyTwoFactorTotp(code: payload.code);
    if (!mounted || backupCodes == null) {
      return;
    }
    await _showBackupCodesDialog(backupCodes);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Two-factor authentication enabled.')),
    );
  }

  Future<void> _disableTwoFactor() async {
    if (!mounted) return;
    final payload = await showDialog<_TwoFactorSecurityPayload>(
      context: context,
      builder: (dialogContext) => const _TwoFactorSecurityDialog(
        title: 'Disable 2FA',
        submitLabel: 'Disable',
      ),
    );
    if (!mounted || payload == null) {
      return;
    }
    final ok =
        await ref.read(authControllerProvider.notifier).disableTwoFactorTotp(
              currentPassword: payload.currentPassword,
              code: payload.code,
            );
    if (!mounted || !ok) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Two-factor authentication disabled.')),
    );
  }

  Future<void> _regenerateBackupCodes() async {
    if (!mounted) return;
    final payload = await showDialog<_TwoFactorSecurityPayload>(
      context: context,
      builder: (dialogContext) => const _TwoFactorSecurityDialog(
        title: 'Regenerate backup codes',
        submitLabel: 'Regenerate',
      ),
    );
    if (!mounted || payload == null) {
      return;
    }
    final backupCodes = await ref
        .read(authControllerProvider.notifier)
        .regenerateTwoFactorBackupCodes(
          currentPassword: payload.currentPassword,
          code: payload.code,
        );
    if (!mounted || backupCodes == null) {
      return;
    }
    await _showBackupCodesDialog(backupCodes);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Backup codes regenerated.')),
    );
  }

  Future<void> _showTwoFactorActions({required bool enabled}) async {
    if (!mounted) return;
    if (!enabled) {
      await _setupTwoFactor();
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.backgroundMid,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Regenerate backup codes'),
                onTap: () => Navigator.of(sheetContext).pop('regen'),
              ),
              ListTile(
                title: const Text('Disable two-factor authentication'),
                onTap: () => Navigator.of(sheetContext).pop('disable'),
              ),
              ListTile(
                title: const Text('Cancel'),
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted) return;
    if (action == 'regen') {
      await _regenerateBackupCodes();
      return;
    }
    if (action == 'disable') {
      await _disableTwoFactor();
    }
  }

  Future<void> _showPasswordDialog({required bool hasPassword}) async {
    if (!mounted) {
      return;
    }
    bool ok;
    if (hasPassword) {
      final payload = await showDialog<_PasswordChangePayload>(
        context: context,
        builder: (dialogContext) => const _ChangePasswordDialog(),
      );
      if (payload == null || !mounted) {
        return;
      }
      ok = await ref.read(authControllerProvider.notifier).changePassword(
            currentPassword: payload.currentPassword,
            newPassword: payload.newPassword,
            confirmPassword: payload.confirmPassword,
          );
    } else {
      final payload = await showDialog<_PasswordSetPayload>(
        context: context,
        builder: (dialogContext) => const _CreatePasswordDialog(),
      );
      if (payload == null || !mounted) {
        return;
      }
      ok = await ref.read(authControllerProvider.notifier).setPassword(
            newPassword: payload.newPassword,
            confirmPassword: payload.confirmPassword,
          );
    }
    if (!mounted) {
      return;
    }
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(hasPassword ? 'Password updated.' : 'Password created.'),
        ),
      );
    }
  }

  Future<void> _signOutAllDevices() async {
    if (!mounted) {
      return;
    }
    final shouldProceed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Sign out all devices?'),
            content: const Text(
              'This will revoke all active sessions and log you out everywhere.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Sign out all'),
              ),
            ],
          ),
        ) ??
        false;
    if (!shouldProceed || !mounted) {
      return;
    }

    final authState = ref.read(authControllerProvider);
    final token = authState.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    try {
      final revoked = await ref
          .read(authApiProvider)
          .revokeAllUserSessions(accessToken: token);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Signed out from $revoked session(s).')),
      );
    } catch (err) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString())),
      );
    }

    await ref.read(authControllerProvider.notifier).logout();
    if (!mounted) {
      return;
    }
    context.go(AppRoutes.auth);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final hasPassword = authState.user?.hasPassword ?? true;
    final hasTwoFactorEnabled = authState.user?.hasTwoFactorEnabled ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: const Text('Privacy & Security'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                _ActionRow(
                  title: hasPassword ? 'Change password' : 'Create password',
                  subtitle: hasPassword
                      ? 'Update your password regularly'
                      : 'Add a password login to this account',
                  onTap: authState.isLoading
                      ? null
                      : () => _showPasswordDialog(hasPassword: hasPassword),
                ),
                _ActionRow(
                  title: hasTwoFactorEnabled
                      ? 'Two-factor authentication: Enabled'
                      : 'Two-factor authentication: Disabled',
                  subtitle: hasTwoFactorEnabled
                      ? 'Manage backup codes or disable 2FA'
                      : 'Add an extra layer of security to login',
                  onTap: authState.isLoading
                      ? null
                      : () => _showTwoFactorActions(
                            enabled: hasTwoFactorEnabled,
                          ),
                ),
                _ActionRow(
                  title: 'Sign out from all devices',
                  subtitle: 'Log out everywhere',
                  onTap: authState.isLoading ? null : _signOutAllDevices,
                  accent: const Color(0xFFD07C7C),
                ),
                _ActionRow(
                  title: 'Terms & Conditions',
                  subtitle: 'Read terms, subscription, and refund policy',
                  onTap: () => context.push(AppRoutes.aboutTermsConditions),
                ),
                _ActionRow(
                  title: 'Privacy Policy',
                  subtitle: 'Read how your data is collected and used',
                  onTap: () => context.push(AppRoutes.aboutPrivacyPolicy),
                ),
                if (authState.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      authState.error!,
                      style: AppTextStyles.subtitle.copyWith(
                        fontSize: 12,
                        color: const Color(0xFFD07C7C),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Color? accent;

  const _ActionRow({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final tone = accent ?? AppColors.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.03),
          border: Border.all(
            color: Colors.white.withOpacity(0.05),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tone,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary.withOpacity(0.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordChangePayload {
  final String currentPassword;
  final String newPassword;
  final String confirmPassword;

  const _PasswordChangePayload({
    required this.currentPassword,
    required this.newPassword,
    required this.confirmPassword,
  });
}

class _PasswordSetPayload {
  final String newPassword;
  final String confirmPassword;

  const _PasswordSetPayload({
    required this.newPassword,
    required this.confirmPassword,
  });
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  String? _localError;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final currentPassword = _currentController.text;
    final newPassword = _newController.text;
    final confirmPassword = _confirmController.text;

    if (currentPassword.isEmpty ||
        newPassword.isEmpty ||
        confirmPassword.isEmpty) {
      setState(() {
        _localError = 'All password fields are required.';
      });
      return;
    }

    Navigator.of(context).pop(
      _PasswordChangePayload(
        currentPassword: currentPassword,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PasswordDialogField(
              controller: _currentController,
              label: 'Current password',
              obscureText: !_showCurrent,
              onToggle: () => setState(() => _showCurrent = !_showCurrent),
            ),
            const SizedBox(height: 12),
            _PasswordDialogField(
              controller: _newController,
              label: 'New password',
              obscureText: !_showNew,
              onToggle: () => setState(() => _showNew = !_showNew),
            ),
            const SizedBox(height: 12),
            _PasswordDialogField(
              controller: _confirmController,
              label: 'Confirm new password',
              obscureText: !_showConfirm,
              onToggle: () => setState(() => _showConfirm = !_showConfirm),
            ),
            if (_localError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _localError!,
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
          child: const Text('Update'),
        ),
      ],
    );
  }
}

class _CreatePasswordDialog extends StatefulWidget {
  const _CreatePasswordDialog();

  @override
  State<_CreatePasswordDialog> createState() => _CreatePasswordDialogState();
}

class _CreatePasswordDialogState extends State<_CreatePasswordDialog> {
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  String? _localError;
  bool _showNew = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final newPassword = _newController.text;
    final confirmPassword = _confirmController.text;

    if (newPassword.isEmpty || confirmPassword.isEmpty) {
      setState(() {
        _localError = 'All password fields are required.';
      });
      return;
    }

    Navigator.of(context).pop(
      _PasswordSetPayload(
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create password'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PasswordDialogField(
              controller: _newController,
              label: 'New password',
              obscureText: !_showNew,
              onToggle: () => setState(() => _showNew = !_showNew),
            ),
            const SizedBox(height: 12),
            _PasswordDialogField(
              controller: _confirmController,
              label: 'Confirm password',
              obscureText: !_showConfirm,
              onToggle: () => setState(() => _showConfirm = !_showConfirm),
            ),
            if (_localError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _localError!,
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
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _PasswordDialogField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool obscureText;
  final VoidCallback onToggle;

  const _PasswordDialogField({
    required this.controller,
    required this.label,
    required this.obscureText,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          onPressed: onToggle,
          icon: Icon(obscureText
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined),
        ),
      ),
    );
  }
}

class _TwoFactorVerifyPayload {
  final String code;

  const _TwoFactorVerifyPayload({required this.code});
}

class _TwoFactorSecurityPayload {
  final String currentPassword;
  final String code;

  const _TwoFactorSecurityPayload({
    required this.currentPassword,
    required this.code,
  });
}

class _TwoFactorSetupDialog extends StatefulWidget {
  final String email;
  final String message;

  const _TwoFactorSetupDialog({
    required this.email,
    required this.message,
  });

  @override
  State<_TwoFactorSetupDialog> createState() => _TwoFactorSetupDialogState();
}

class _TwoFactorSetupDialogState extends State<_TwoFactorSetupDialog> {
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
      setState(() => _error = 'Enter verification code.');
      return;
    }
    Navigator.of(context).pop(_TwoFactorVerifyPayload(code: code));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set up two-factor'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message.isNotEmpty
                ? widget.message
                : 'A verification code was sent to your email.'),
            const SizedBox(height: 10),
            if (widget.email.isNotEmpty)
              Text(
                'Destination: ${widget.email}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _codeController,
              decoration: const InputDecoration(
                labelText: 'Email verification code',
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
          child: const Text('Verify & Enable'),
        ),
      ],
    );
  }
}

class _TwoFactorSecurityDialog extends StatefulWidget {
  final String title;
  final String submitLabel;

  const _TwoFactorSecurityDialog({
    required this.title,
    required this.submitLabel,
  });

  @override
  State<_TwoFactorSecurityDialog> createState() =>
      _TwoFactorSecurityDialogState();
}

class _TwoFactorSecurityDialogState extends State<_TwoFactorSecurityDialog> {
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  String? _error;
  bool _showPassword = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    final currentPassword = _passwordController.text;
    final code = _codeController.text.trim();
    if (currentPassword.isEmpty || code.isEmpty) {
      setState(() => _error = 'Current password and code are required.');
      return;
    }
    Navigator.of(context).pop(
      _TwoFactorSecurityPayload(
        currentPassword: currentPassword,
        code: code,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _passwordController,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: 'Current password',
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _codeController,
              decoration: const InputDecoration(
                labelText: 'Backup code',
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
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}

class _BackgroundLayers extends StatelessWidget {
  const _BackgroundLayers();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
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
    );
  }
}
