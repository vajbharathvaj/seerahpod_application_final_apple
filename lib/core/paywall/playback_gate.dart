import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/auth_providers.dart';
import '../../features/profile/presentation/subscription_billing_providers.dart';
import '../audio/audio_providers.dart';
import 'paywall_utils.dart';
import 'subscription_status_utils.dart';

Future<bool> blockPlaybackIfLocked(
  BuildContext context,
  WidgetRef ref, {
  String message = 'Upgrade to continue listening.',
}) async {
  if (!context.mounted) {
    return true;
  }

  final localBilling = ref.read(subscriptionBillingControllerProvider);
  if (localBilling.hasActiveEntitlement) {
    return false;
  }

  final authState = ref.read(authControllerProvider);
  final accessToken = authState.accessToken;
  if (!authState.isAuthenticated ||
      accessToken == null ||
      accessToken.isEmpty) {
    return false;
  }

  var shouldBlock = false;
  var errorMessage = message;
  try {
    final payload = await ref.read(authApiProvider).getSubscriptionStatus(
          accessToken: accessToken,
        );
    final isActive = subscriptionStatusIsActive(payload);
    final isLocked = subscriptionStatusIsPaywallLocked(payload);
    shouldBlock = !isActive && isLocked;
  } catch (err) {
    if (isPaywallRequiredError(err)) {
      shouldBlock = true;
      errorMessage = paywallErrorMessage(err);
    }
  }

  if (!shouldBlock) {
    return false;
  }

  await ref.read(audioHandlerProvider).pause();
  if (!context.mounted) {
    return true;
  }
  await showPaywallUpgradeDialog(context, message: errorMessage);
  return true;
}

