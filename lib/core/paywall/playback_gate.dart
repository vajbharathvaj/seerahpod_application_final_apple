import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_providers.dart';
import '../../features/profile/presentation/plan_upgrade_screen.dart';
import '../../features/profile/presentation/subscription_billing_providers.dart';
import '../audio/audio_providers.dart';
import '../audio/seerah_audio_handler.dart';
import '../config/platform_config_api.dart';
import '../routing/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/media_url.dart';
import 'paywall_utils.dart';
import 'subscription_status_utils.dart';

// Same fixed teaser the backend already swaps a premium track's real
// audio_url for when a caller has no subscription (see
// PREMIUM_LOCKED_MEDIA_URL / _mask_premium_track_media in the backend) -
// hardcoded here too so the per-track gate below can start it directly
// without needing the tapped track's own (already-overridden) audioUrl.
const String _premiumLockedTeaserUrl =
    'https://seerahpod.com/media/paywall/premium-locked-message.mp3';

/// Modal dialog (not a full-screen push, so it can never race the caller's
/// own navigation) shown when tapping a premium track - same card design as
/// the Plan Upgrade screen (icon, price, feature list, upgrade button),
/// just presented as a popup instead of a separate screen. Returns true if
/// the user tapped "Upgrade to Plus", false for close/dismiss - either way
/// the dialog is what's awaited, so the caller can reliably stop the
/// teaser audio right after, regardless of which button was pressed.
final premiumTrackDialogOpenProvider = StateProvider<bool>((ref) => false);

bool isPremiumTeaser(MediaItem? item) {
  final uri = Uri.tryParse(item?.id ?? '');
  return uri?.path == '/media/paywall/premium-locked-message.mp3';
}

/// Queue playback already has the teaser loaded. Show the same upgrade popup
/// without replacing that queue with the standalone preview used by row taps.
Future<void> showQueuedPremiumTrackDialog(
    BuildContext context, WidgetRef ref, MediaItem item) async {
  if (!context.mounted || ref.read(premiumTrackDialogOpenProvider)) return;
  final handler = ref.read(audioHandlerProvider);
  final wantsUpgrade = await _showPremiumTrackDialog(context, ref);
  final current = handler.mediaItem.value;
  if (isPremiumTeaser(current) &&
      current?.extras?['trackId'] == item.extras?['trackId']) {
    await handler.pause();
  }
  if (wantsUpgrade && context.mounted) {
    unawaited(context.push(AppRoutes.subscription));
  }
}

Future<bool> _showPremiumTrackDialog(
    BuildContext context, WidgetRef ref) async {
  if (ref.read(premiumTrackDialogOpenProvider)) return false;
  final dialogState = ref.read(premiumTrackDialogOpenProvider.notifier);
  dialogState.state = true;
  try {
    return await _buildPremiumTrackDialog(context, ref);
  } finally {
    dialogState.state = false;
  }
}

Future<bool> _buildPremiumTrackDialog(
    BuildContext context, WidgetRef ref) async {
  ref.read(subscriptionBillingControllerProvider.notifier).refresh();
  var wantsUpgrade = false;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return Consumer(
        builder: (context, ref, _) {
          final billing = ref.watch(subscriptionBillingControllerProvider);
          final productTitle = billing.product?.title.trim().isNotEmpty == true
              ? billing.product!.title.trim()
              : 'SeerahPod Plus';
          final productPrice = billing.product?.price;

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: AppColors.backgroundMid,
                border: Border.all(
                  color: AppColors.accentGreen.withOpacity(0.45),
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.45),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                  BoxShadow(
                    color: AppColors.accentGreen.withOpacity(0.12),
                    blurRadius: 32,
                    spreadRadius: -6,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.accentGreen,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.accentGreen.withOpacity(0.28),
                              AppColors.accentGreen.withOpacity(0.12),
                            ],
                          ),
                          border: Border.all(
                            color: AppColors.accentGreen.withOpacity(0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: AppColors.accentGreen,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Upgrade to Plus',
                          style: AppTextStyles.brandTitle.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    productTitle,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withOpacity(0.92),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (billing.isLoading && productPrice == null)
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.accentGreen.withOpacity(0.9),
                          ),
                        ),
                      if (billing.isLoading && productPrice == null)
                        const SizedBox(width: 8),
                      Text(
                        subscriptionProductPriceText(billing.product),
                        style: AppTextStyles.brandTitle.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accentGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const PlanUpgradeFeatureRow(label: 'Ad-free listening'),
                  const PlanUpgradeFeatureRow(
                      label: 'Unlimited premium tracks'),
                  const PlanUpgradeFeatureRow(label: 'Background playback'),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () {
                        wantsUpgrade = true;
                        Navigator.of(dialogContext).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        'Upgrade to Plus',
                        style: AppTextStyles.brandTitle.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Final price is confirmed in $subscriptionStoreName before purchase.',
                    style: AppTextStyles.subtitle.copyWith(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  return wantsUpgrade;
}

Future<bool> blockPlaybackIfLocked(
  BuildContext context,
  WidgetRef ref, {
  String message = 'Upgrade to continue listening.',
  bool isPremiumTrack = false,
}) async {
  if (!context.mounted) {
    return true;
  }

  final localBilling = ref.read(subscriptionBillingControllerProvider);
  final nowUtc = DateTime.now().toUtc();
  final renewalUtc = localBilling.renewalDate?.toUtc();
  final expiredByDate = renewalUtc != null && !renewalUtc.isAfter(nowUtc);
  final hasEffectiveEntitlement =
      localBilling.hasActiveEntitlement && !expiredByDate;
  final hasBackendVerifiedEntitlement =
      localBilling.entitlementSource == BillingEntitlementSource.backend;
  if (hasEffectiveEntitlement && hasBackendVerifiedEntitlement) {
    return false;
  }

  if (isPremiumTrack) {
    // Per-track gate: block the caller's own navigation (e.g. opening the
    // full player screen) - a modal dialog (not a full-screen push) shows
    // the prompt instead, so there's nothing for it to race. The dialog
    // must show unconditionally, so the 6-second "upgrade" teaser (same
    // file the backend already swaps a premium track's real audio for -
    // see PREMIUM_LOCKED_MEDIA_URL / _mask_premium_track_media) is loaded
    // fire-and-forget: if it fails or hangs for any reason, the dialog
    // still has to show. Stop it again once the dialog is dismissed - by
    // either button.
    final handler = ref.read(audioHandlerProvider);
    unawaited(() async {
      try {
        // Same admin-uploaded advertisement image the backend already
        // falls back to for a masked premium track's cover (see
        // _get_premium_locked_cover_url in the backend) - fetched here too
        // so the mini-player/full player show it instead of a blank cover.
        final adImageUrl = resolveMediaUrl(
          await ref.read(platformConfigApiProvider).getAdvertisementImageUrl(),
        );
        await handler.customAction(SeerahAudioHandler.actionLoadTrack, {
          'title': 'Premium Track',
          'artist': 'SeerahPod',
          'audioUrl': _premiumLockedTeaserUrl,
          if (adImageUrl != null) 'coverImageUrl': adImageUrl,
          if (adImageUrl != null) 'coverImageUrls': [adImageUrl],
          'source': 'paywall',
        });
        await handler.play();
      } catch (_) {
        // Best-effort - the paywall dialog itself is what matters.
      }
    }());

    final wantsUpgrade = await _showPremiumTrackDialog(context, ref);
    try {
      await handler.pause();
    } catch (_) {}
    if (wantsUpgrade && context.mounted) {
      unawaited(context.push(AppRoutes.subscription));
    }
    return true;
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
          forceGoogleRefresh: true,
        );
    shouldBlock = subscriptionStatusIsPaywallLocked(payload);
  } catch (err) {
    if (isPaywallRequiredError(err)) {
      shouldBlock = true;
      errorMessage = paywallErrorMessage(err);
    } else {
      shouldBlock = false;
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
