import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

class TermsConditionsScreen extends StatelessWidget {
  const TermsConditionsScreen({super.key});

  static const String _effectiveDate = 'April 28, 2026';
  static const String _lastUpdated = 'April 28, 2026';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Terms & Conditions'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                SelectableText(
                  'Seerah Pod Terms & Conditions',
                  style: AppTextStyles.brandTitle.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  'Effective date: $_effectiveDate\nLast updated: $_lastUpdated',
                  style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 16),
                const _PolicySection(
                  title: '1. Acceptance of Terms',
                  body:
                      'By using Seerah Pod, you agree to these Terms & Conditions.',
                ),
                const _PolicySection(
                  title: '2. Use of the App',
                  body:
                      'Seerah Pod is provided for personal, non-commercial use and for educational and informational purposes.',
                ),
                const _PolicySection(
                  title: '3. User Accounts',
                  body:
                      'You are responsible for activity on your account and for maintaining the confidentiality of your login credentials.',
                ),
                const _PolicySection(
                  title: '4. Content Ownership',
                  body:
                      'All Seerah Pod content, including audio, text, and branding, is owned by Seerah Pod and may not be copied or distributed without permission.',
                ),
                const _PolicySection(
                  title: '5. Acceptable Use',
                  body:
                      'Users must not use the app illegally, attempt hacking or reverse engineering, or disrupt app services.',
                ),
                const _PolicySection(
                  title: '6. Subscription & Payments',
                  body:
                      'Subscriptions are billed on a recurring basis and are processed through app stores. You can cancel subscriptions anytime through your store account settings.',
                ),
                const _PolicySection(
                  title: '7. Limitation of Liability',
                  body:
                      'Seerah Pod is not responsible for service interruptions or for personal interpretation of content.',
                ),
                const _PolicySection(
                  title: '8. Termination',
                  body:
                      'We may suspend or terminate accounts that violate these terms or abuse the service.',
                ),
                const _PolicySection(
                  title: '9. Governing Law',
                  body: 'These terms are governed by the laws of India.',
                ),
                const _PolicySection(
                  title: '10. Contact',
                  body:
                      'Seerah Pod Support Team\nEmail: privacy@seerahpod.com\nSupport: In-app Help & Support chat',
                ),
                const _PolicySection(
                  title: '11. Subscription & Refund Policy',
                  body:
                      'All subscriptions are prepaid and non-refundable, except where required by applicable laws or platform policies.\n\nSubscriptions renew automatically unless cancelled before the current billing cycle ends.\n\nUsers can manage or cancel subscriptions in their Google Play or Apple App Store account settings.\n\nEligible refund requests must be processed through the platform billing system used for purchase. Seerah Pod does not directly issue refunds for third-party platform purchases.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  final String title;
  final String body;

  const _PolicySection({
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withValues(alpha: 0.03),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            title,
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            body,
            style: AppTextStyles.subtitle.copyWith(
              fontSize: 12,
              height: 1.45,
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
