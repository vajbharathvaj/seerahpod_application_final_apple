import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../routing/app_routes.dart';

class PaywallNavigationGate {
  PaywallNavigationGate._();

  static bool _locked = false;

  static bool tryAcquire() {
    if (_locked) {
      return false;
    }
    _locked = true;
    return true;
  }

  static void release() {
    _locked = false;
  }
}

class PaywallRequiredException implements Exception {
  final String message;
  final String code;

  const PaywallRequiredException({
    required this.message,
    this.code = 'paywall_required',
  });

  @override
  String toString() => message;
}

bool isPaywallRequiredError(Object err) {
  if (err is PaywallRequiredException) {
    return true;
  }
  final raw = err.toString().toLowerCase();
  return raw.contains('paywall_required');
}

String paywallErrorMessage(Object err) {
  if (err is PaywallRequiredException) {
    return err.message;
  }
  return 'Upgrade to continue.';
}

bool _isPaywallRoute(String location) {
  return location.startsWith(AppRoutes.planUpgrade) ||
      location.startsWith(AppRoutes.subscription);
}

Future<bool> pushPaywallUpgradeRoute(GoRouter router) async {
  if (!PaywallNavigationGate.tryAcquire()) {
    return false;
  }

  try {
    final location = router.routeInformationProvider.value.uri.toString();
    if (_isPaywallRoute(location)) {
      return false;
    }
    await router.push(AppRoutes.planUpgrade);
    return true;
  } finally {
    PaywallNavigationGate.release();
  }
}

Future<void> showPaywallUpgradeDialog(
  BuildContext context, {
  String? message,
}) async {
  if (!context.mounted) {
    return;
  }
  if (!PaywallNavigationGate.tryAcquire()) {
    return;
  }

  try {
    final location = GoRouterState.of(context).uri.toString();
    if (_isPaywallRoute(location)) {
      return;
    }
    final normalizedMessage = (message ?? '').trim();
    if (normalizedMessage.isNotEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(normalizedMessage),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    }
    await context.push(AppRoutes.planUpgrade);
  } finally {
    PaywallNavigationGate.release();
  }
}
