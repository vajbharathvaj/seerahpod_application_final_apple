import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'subscription_billing_providers.dart';

class PlanUpgradeScreen extends ConsumerStatefulWidget {
  const PlanUpgradeScreen({super.key});

  @override
  ConsumerState<PlanUpgradeScreen> createState() => _PlanUpgradeScreenState();
}

class _PlanUpgradeScreenState extends ConsumerState<PlanUpgradeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(subscriptionBillingControllerProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final billing = ref.watch(subscriptionBillingControllerProvider);
    final productTitle = billing.product?.title.trim().isNotEmpty == true
        ? billing.product!.title.trim()
        : fallbackPremiumPlanTitle;
    final productPrice = billing.product?.price;

    return Scaffold(
      body: Stack(
        children: [
          const _UpgradeBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: () {
                        final router = GoRouter.of(context);
                        if (router.canPop()) {
                          context.pop();
                          return;
                        }
                        context.go(AppRoutes.home);
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.12),
                          Colors.white.withValues(alpha: 0.04),
                        ],
                      ),
                      border: Border.all(
                        color: AppColors.accentGreen.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.accentGreen
                                    .withValues(alpha: 0.18),
                              ),
                              child: Icon(
                                Icons.workspace_premium_rounded,
                                color: AppColors.accentGreen
                                    .withValues(alpha: 0.95),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Upgrade to Plus',
                                style: AppTextStyles.brandTitle.copyWith(
                                  fontSize: 26,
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
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.92),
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
                                  color: AppColors.accentGreen
                                      .withValues(alpha: 0.9),
                                ),
                              ),
                            if (billing.isLoading && productPrice == null)
                              const SizedBox(width: 8),
                            Text(
                              subscriptionProductPriceText(billing.product),
                              style: AppTextStyles.brandTitle.copyWith(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accentGreen
                                    .withValues(alpha: 0.96),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const _FeatureRow(label: 'Ad-free listening'),
                        const _FeatureRow(label: 'Unlimited premium tracks'),
                        const _FeatureRow(label: 'Background playback'),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () =>
                                context.push(AppRoutes.subscription),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryGreen
                                  .withValues(alpha: 0.92),
                              foregroundColor: Colors.black,
                              shape: const StadiumBorder(),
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
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PlanUpgradeFeatureRow extends StatelessWidget {
  final String label;

  const PlanUpgradeFeatureRow({super.key, required this.label});

  @override
  Widget build(BuildContext context) => _FeatureRow(label: label);
}

class _FeatureRow extends StatelessWidget {
  final String label;

  const _FeatureRow({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accentGreen.withValues(alpha: 0.15),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 16,
              color: AppColors.accentGreen,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpgradeBackground extends StatelessWidget {
  const _UpgradeBackground();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.4,
              colors: [
                Color(0xFF0E251A),
                Color(0xFF07100B),
                Color(0xFF030705),
              ],
            ),
          ),
        ),
        _GlowDot(alignment: Alignment(-0.9, -0.8), size: 120),
        _GlowDot(alignment: Alignment(0.8, -0.5), size: 160),
        _GlowDot(alignment: Alignment(-0.7, 0.1), size: 110),
        _GlowDot(alignment: Alignment(0.85, 0.45), size: 140),
        _GlowDot(alignment: Alignment(-0.4, 0.8), size: 90),
      ],
    );
  }
}

class _GlowDot extends StatelessWidget {
  final Alignment alignment;
  final double size;

  const _GlowDot({
    required this.alignment,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppColors.accentGreen.withValues(alpha: 0.22),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
