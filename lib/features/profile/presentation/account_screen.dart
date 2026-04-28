import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../auth/presentation/auth_providers.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  static const String _accountDeletionRequestUrl =
      'https://seerahpod.com/account-deletion';

  Future<void> _openAccountDeletionRequestLink() async {
    final uri = Uri.parse(_accountDeletionRequestUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Unable to open deletion request link.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Unable to open deletion request link.')),
        );
      }
    }
  }

  Future<void> _showEditProfileDialog(String currentUsername) async {
    if (!mounted) {
      return;
    }
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _EditProfileDialog(
        initialUsername: currentUsername,
      ),
    );
    if (username == null || username.isEmpty || !mounted) {
      return;
    }
    final ok = await ref
        .read(authControllerProvider.notifier)
        .updateUsername(username: username);
    if (!mounted) {
      return;
    }
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username updated.')),
      );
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

  Future<void> _deleteAccount() async {
    if (!mounted) {
      return;
    }
    final shouldDelete = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Delete account?'),
            content: const Text(
              'This action is permanent. Your account and related data will be removed.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
    if (!shouldDelete || !mounted) {
      return;
    }

    final ok = await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!mounted || !ok) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Account deleted.')),
    );
    context.go(AppRoutes.auth);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final username = user?.displayName ?? 'User';
    final email = user?.email ?? 'No email';
    final hasPassword = user?.hasPassword ?? true;

    return _ProfileScaffold(
      title: 'Account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InputField(label: 'Username', value: username),
          const SizedBox(height: 16),
          _InputField(label: 'Email address', value: email),
          const SizedBox(height: 24),
          _PrimaryButton(
            label: 'Edit profile',
            onPressed: authState.isLoading
                ? null
                : () => _showEditProfileDialog(username),
          ),
          const SizedBox(height: 12),
          _SecondaryButton(
            label: hasPassword ? 'Change password' : 'Create password',
            onPressed: authState.isLoading
                ? null
                : () => _showPasswordDialog(hasPassword: hasPassword),
          ),
          const SizedBox(height: 12),
          _DangerButton(
            label: 'Delete account',
            onPressed: authState.isLoading ? null : _deleteAccount,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed:
                authState.isLoading ? null : _openAccountDeletionRequestLink,
            child: Text(
              'Account deletion request link',
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 12,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          if (authState.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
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

class _EditProfileDialog extends StatefulWidget {
  final String initialUsername;

  const _EditProfileDialog({
    required this.initialUsername,
  });

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController _controller;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUsername);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Username',
                hintText: 'Enter username',
              ),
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
          onPressed: () {
            final username = _controller.text.trim();
            if (username.isEmpty) {
              setState(() {
                _localError = 'Username is required.';
              });
              return;
            }
            Navigator.of(context).pop(username);
          },
          child: const Text('Save'),
        ),
      ],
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

class _ProfileScaffold extends StatelessWidget {
  final String title;
  final Widget child;

  const _ProfileScaffold({required this.title, required this.child});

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
        title: Text(title),
        centerTitle: false,
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [child],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundLayers extends StatelessWidget {
  const _BackgroundLayers();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const DecoratedBox(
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
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.2,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                  stops: const [0.6, 1.0],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InputField extends StatelessWidget {
  final String label;
  final String value;

  const _InputField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(
          color: AppColors.textSecondary.withOpacity(0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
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
      height: 48,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.glowGreen,
          foregroundColor: Colors.black,
          shape: const StadiumBorder(),
          elevation: 4,
          shadowColor: AppColors.glowGreen.withOpacity(0.35),
        ),
        child: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 14,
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
  final VoidCallback? onPressed;

  const _SecondaryButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          shape: const StadiumBorder(),
          side: BorderSide(
            color: AppColors.textSecondary.withOpacity(0.35),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _DangerButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _DangerButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFD07C7C),
          shape: const StadiumBorder(),
          side: BorderSide(
            color: const Color(0xFFD07C7C).withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: const Color(0xFFD07C7C),
          ),
        ),
      ),
    );
  }
}
