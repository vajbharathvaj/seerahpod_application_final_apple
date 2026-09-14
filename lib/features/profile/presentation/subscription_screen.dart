import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'subscription_billing_providers.dart';

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  @override
  Widget build(BuildContext context) {
    return _ProfileScaffold(
      title: 'Subscription & Payments',
      child: _SubscriptionBody(),
    );
  }
}

class _SubscriptionBody extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(subscriptionBillingControllerProvider);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      shrinkWrap: true,
      children: [
        _PlanCard(state: state),
        const SizedBox(height: 12),
        if (state.statusMessage != null &&
            state.statusMessage!.trim().isNotEmpty)
          _InlineNotice(
            text: state.statusMessage!,
            color: AppColors.glowGreen,
          ),
        if (state.error != null && state.error!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _InlineNotice(
            text: state.error!,
            color: const Color(0xFFD07C7C),
          ),
        ],
      ],
    );
  }
}

class _PlanCard extends ConsumerWidget {
  final SubscriptionBillingState state;

  const _PlanCard({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(subscriptionBillingControllerProvider.notifier);
    String primaryLabel;
    VoidCallback? onPrimary;
    final bool isBusy = state.isLoading ||
        state.isPurchasing ||
        state.isPurchasePending ||
        state.isRestoring;

    if (!state.isStoreAvailable) {
      primaryLabel = '$subscriptionStoreName unavailable';
      onPrimary = null;
    } else if (state.hasActiveEntitlement) {
      primaryLabel = 'Manage in $subscriptionStoreName';
      onPrimary = isBusy
          ? null
          : () => unawaited(
                controller.openSubscriptionManagement(),
              );
    } else if (state.product != null) {
      primaryLabel =
          isBusy ? 'Checking status...' : 'Subscribe ${state.product!.price}';
      onPrimary = isBusy ? null : controller.buyPremium;
    } else if (state.isPurchasing) {
      primaryLabel = 'Opening checkout...';
      onPrimary = null;
    } else if (state.isPurchasePending) {
      primaryLabel = 'Waiting for confirmation...';
      onPrimary = null;
    } else {
      primaryLabel = state.isLoading ? 'Loading...' : 'Retry loading plan';
      onPrimary = state.isLoading
          ? null
          : () => unawaited(
                controller.refresh(
                  showLoading: true,
                  forceGoogleRefresh: true,
                ),
              );
    }

    final title = state.product?.title.trim().isNotEmpty == true
        ? state.product!.title
        : fallbackPremiumPlanTitle;
    final renewalText = state.renewalDate != null
        ? (state.isCancellationPending
            ? 'Will cancel on ${_formatDate(state.renewalDate!)}'
            : 'Renews on ${_formatDate(state.renewalDate!)}')
        : state.hasActiveEntitlement
            ? 'Premium is active on this account'
            : state.isStoreAvailable
                ? 'Auto-renewing subscription'
                : 'Connect to $subscriptionStoreName and refresh';

    final (badgeLabel, badgeColor) = _subscriptionBadge(state);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.09),
            Colors.white.withValues(alpha: 0.02),
          ],
        ),
        border: Border.all(color: AppColors.glowGreen.withValues(alpha: 0.32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: badgeColor.withValues(alpha: 0.18),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  badgeLabel,
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
              const Spacer(),
              if (state.isLoading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.glowGreen.withValues(alpha: 0.9),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subscriptionProductPriceText(state.product),
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.glowGreen.withValues(alpha: 0.95),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            renewalText,
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: onPrimary,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.glowGreen,
                foregroundColor: Colors.black,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.18),
                disabledForegroundColor: Colors.white.withValues(alpha: 0.72),
                shape: const StadiumBorder(),
              ),
              child: Text(
                primaryLabel,
                style: AppTextStyles.brandTitle.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: onPrimary != null ? Colors.black : Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

(String, Color) _subscriptionBadge(SubscriptionBillingState state) {
  if (state.hasActiveEntitlement && state.isCancellationPending) {
    return ('CANCELS AT PERIOD END', const Color(0xFFE3B341));
  }
  if (state.hasActiveEntitlement) {
    return ('ACTIVE', AppColors.glowGreen);
  }
  if (state.isPurchasePending) {
    return ('PENDING', const Color(0xFFE3B341));
  }
  if (!state.isStoreAvailable) {
    return ('UNAVAILABLE', const Color(0xFFD07C7C));
  }
  return ('NOT SUBSCRIBED', Colors.white.withValues(alpha: 0.82));
}

class _InlineNotice extends StatelessWidget {
  final String text;
  final Color color;

  const _InlineNotice({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: AppTextStyles.subtitle.copyWith(
          fontSize: 12,
          color: Colors.white.withValues(alpha: 0.92),
        ),
      ),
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
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: child,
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
                    Colors.black.withValues(alpha: 0.7),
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

String _formatDate(DateTime dateTime) {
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
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}
