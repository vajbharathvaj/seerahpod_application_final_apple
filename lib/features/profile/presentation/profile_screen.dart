import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/routing/app_routes.dart';
import '../../auth/presentation/auth_providers.dart';
import 'subscription_billing_providers.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () async {
            final didPop = await Navigator.of(context).maybePop();
            if (!didPop && context.mounted) {
              context.go(AppRoutes.home);
            }
          },
        ),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                const _ProfileHeader(),
                const SizedBox(height: 24),
                const _SubscriptionCard(),
                const SizedBox(height: 26),
                const _SectionLabel(title: 'Account & Settings'),
                const SizedBox(height: 12),
                const _SettingsGroup(),
                const SizedBox(height: 26),
                const _LogoutButton(),
              ],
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
        Positioned(
          top: -160,
          right: -120,
          child: _Glow(
            color: AppColors.glowGreen.withOpacity(0.08),
            size: 280,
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

class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final displayName = (user?.displayName ?? '').trim().isEmpty
        ? 'User'
        : user!.displayName.trim();
    final email =
        (user?.email ?? '').trim().isEmpty ? 'No email' : user!.email.trim();
    final initials = _initials(displayName);

    return Column(
      children: [
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withOpacity(0.12),
                    Colors.white.withOpacity(0.04),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withOpacity(0.12),
                ),
              ),
              child: Center(
                child: Text(
                  initials,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            GestureDetector(
              onTap: () => context.push(AppRoutes.account),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.08),
                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                ),
                child: Icon(
                  Icons.edit,
                  size: 14,
                  color: AppColors.textSecondary.withOpacity(0.9),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          displayName,
          style: AppTextStyles.brandTitle.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          email,
          style: AppTextStyles.subtitle.copyWith(fontSize: 13),
        ),
      ],
    );
  }

  static String _initials(String text) {
    final parts = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((value) => value.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'U';
    }
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return (parts.first[0] + parts[1][0]).toUpperCase();
  }
}

class _SubscriptionCard extends ConsumerWidget {
  const _SubscriptionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billing = ref.watch(subscriptionBillingControllerProvider);
    final title = billing.product?.title.trim().isNotEmpty == true
        ? billing.product!.title
        : fallbackPremiumPlanTitle;
    final subtitle = _subscriptionSubtitle(billing);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withOpacity(0.06),
        border: Border.all(
          color: AppColors.glowGreen.withOpacity(0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.glowGreen.withOpacity(0.15),
            ),
            child: Icon(
              Icons.star,
              color: AppColors.glowGreen.withOpacity(0.9),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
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
          TextButton(
            onPressed: () => context.push(AppRoutes.subscription),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.glowGreen.withOpacity(0.9),
            ),
            child: const Text('Manage'),
          ),
        ],
      ),
    );
  }

  static String _subscriptionSubtitle(SubscriptionBillingState billing) {
    if (billing.isLoading && billing.product == null) {
      return 'Fetching live plan details from $subscriptionStoreName...';
    }
    if (!billing.isStoreAvailable) {
      return '$subscriptionStoreName billing unavailable on this device';
    }
    if (billing.hasActiveEntitlement) {
      if (billing.renewalDate != null) {
        return billing.isCancellationPending
            ? 'Will cancel on ${_formatDate(billing.renewalDate!)}'
            : 'Active - renews on ${_formatDate(billing.renewalDate!)}';
      }
      return 'Active premium subscription';
    }
    if (billing.product != null) {
      return subscriptionProductPriceText(billing.product);
    }
    return subscriptionProductPriceText(null);
  }

  static String _formatDate(DateTime dateTime) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = dateTime.toLocal();
    return '${months[local.month - 1]} ${local.day}';
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;

  const _SectionLabel({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTextStyles.brandTitle.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary.withOpacity(0.9),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SettingsRow(
          icon: Icons.person_outline,
          label: 'Account',
          onTap: () => context.push(AppRoutes.account),
        ),
        _SettingsRow(
          icon: Icons.credit_card,
          label: 'Subscription & Payments',
          onTap: () => context.push(AppRoutes.subscription),
        ),
        _SettingsRow(
          icon: Icons.tune,
          label: 'Playback Settings',
          onTap: () => context.push(AppRoutes.playback),
        ),
        _SettingsRow(
          icon: Icons.notifications_outlined,
          label: 'Notifications',
          onTap: () => context.push(AppRoutes.notifications),
        ),
        _SettingsRow(
          icon: Icons.offline_pin_outlined,
          label: 'Offline Songs',
          onTap: () => context.push(AppRoutes.downloads),
        ),
        _SettingsRow(
          icon: Icons.lock_outline,
          label: 'Privacy & Security',
          onTap: () => context.push(AppRoutes.privacy),
        ),
        _SettingsRow(
          icon: Icons.help_outline,
          label: 'Help & Support',
          onTap: () => context.push(AppRoutes.help),
        ),
        _SettingsRow(
          icon: Icons.info_outline,
          label: 'About Seerah Pod',
          onTap: () => context.push(AppRoutes.about),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: AppColors.iconInactive.withOpacity(0.9)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.brandTitle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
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

class _LogoutButton extends ConsumerWidget {
  const _LogoutButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: authState.isLoading
            ? null
            : () async {
                await ref.read(authControllerProvider.notifier).logout();
                if (!context.mounted) return;
                context.go(AppRoutes.auth);
              },
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(
            color: const Color(0xFFD07C7C).withOpacity(0.5),
          ),
          foregroundColor: const Color(0xFFD07C7C),
        ),
        child: const Text('Log out'),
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
