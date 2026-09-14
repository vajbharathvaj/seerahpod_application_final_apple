import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String _effectiveDate = 'February 25, 2026';
  static const String _lastUpdated = 'February 25, 2026';
  static const String _accountDeletionUrl =
      'https://seerahpod.com/account-deletion';

  Future<void> _openAccountDeletionLink(BuildContext context) async {
    final uri = Uri.parse(_accountDeletionUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open deletion link.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open deletion link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Privacy Policy'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                SelectableText(
                  'Seerah Pod Privacy Policy',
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
                  title: '1. Scope',
                  body:
                      'This Privacy Policy explains how Seerah Pod collects, uses, stores, and discloses personal information when you use our mobile applications, websites, and related services (the "Service"). By using Seerah Pod, you agree to this Privacy Policy.',
                ),
                const _PolicySection(
                  title: '2. Information We Collect',
                  body:
                      'Account information: name, username, email address, authentication provider, and account status.\n\nAuthentication and security information: password hash (if email login is used), session tokens, login metadata, two-factor authentication status, backup codes, and security event logs.\n\nUsage information: listening activity, track interactions (including liked songs), playlist interactions, search queries, in-app support messages, notification activity, and app preferences.\n\nDevice and technical information: app version, device model, OS version, language/region, push token, IP-derived region, and diagnostic logs.\n\nContent information: media metadata and any files you explicitly upload or send through support workflows.',
                ),
                const _PolicySection(
                  title: '3. Information From Third Parties',
                  body:
                      'If you sign in with Google, we receive limited profile data such as your verified email, Google subject identifier, and basic account profile details needed to authenticate and operate your account.',
                ),
                const _PolicySection(
                  title: '4. How We Use Information',
                  body:
                      'We use personal information to:\n\nProvide and maintain the Service, including playback, recommendations, offline downloads, account management, and support chat.\n\nSecure accounts and prevent abuse, fraud, and unauthorized access.\n\nPersonalize your experience, including saved preferences and listening history.\n\nOperate communications such as security notices, account messages, and service notifications.\n\nAnalyze reliability and performance, fix bugs, and improve product quality.\n\nComply with legal obligations and enforce our terms and policies.',
                ),
                const _PolicySection(
                  title: '5. Legal Bases (Where Applicable)',
                  body:
                      'Depending on your location, our legal bases may include performance of a contract (to provide the Service), legitimate interests (security and product improvement), consent (where required), and legal obligations.',
                ),
                const _PolicySection(
                  title: '6. How We Share Information',
                  body:
                      'We do not sell personal information.\n\nWe may share information with:\n\nInfrastructure, hosting, analytics, communications, and customer-support providers acting on our instructions.\n\nIdentity providers (for sign-in), payment processors (for subscription billing), and platform services (Apple/Google) as needed for account and subscription operations.\n\nLaw enforcement or regulators when required by law or to protect rights, safety, and platform integrity.\n\nA successor entity in connection with a merger, acquisition, financing, or asset transfer, subject to confidentiality and applicable law.',
                ),
                const _PolicySection(
                  title: '7. Data Retention',
                  body:
                      'We retain information for as long as needed to provide the Service, operate the business, resolve disputes, enforce agreements, and meet legal obligations. Retention periods vary by data type and legal requirements. When information is no longer required, we delete or de-identify it.',
                ),
                const _PolicySection(
                  title: '8. Security',
                  body:
                      'We use administrative, technical, and organizational safeguards designed to protect personal information, including access controls, encryption in transit, secure credential handling, and monitoring. No method of transmission or storage is guaranteed to be 100% secure.',
                ),
                const _PolicySection(
                  title: '9. International Transfers',
                  body:
                      'Your information may be processed in countries other than where you live. When required, we implement appropriate safeguards for international transfers under applicable law.',
                ),
                const _PolicySection(
                  title: '10. Children\'s Privacy',
                  body:
                      'Seerah Pod is not directed to children under 13 (or the minimum age required by local law), and we do not knowingly collect personal information from children without legally valid consent. If you believe a child has provided personal information, contact us to request deletion.',
                ),
                const _PolicySection(
                  title: '11. Your Rights and Choices',
                  body:
                      'Depending on your location, you may have rights to access, correct, delete, or export your personal information, and to object to or restrict certain processing.\n\nYou can also:\n\nManage account profile data in-app.\n\nChange security settings and revoke sessions.\n\nRequest account or data deletion by contacting us.\n\nOpt out of non-essential notifications in app settings.',
                ),
                const _PolicySection(
                  title: '12. Account and Data Deletion Requests',
                  body:
                      'To request deletion of your account or personal data, contact Seerah Pod Support in-app or email privacy@seerahpod.com from your registered account email. We may need to verify your identity before processing the request.',
                ),
                Container(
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
                      TextButton.icon(
                        onPressed: () => _openAccountDeletionLink(context),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Request Account Deletion'),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        _accountDeletionUrl,
                        style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const _PolicySection(
                  title: '13. Changes to This Policy',
                  body:
                      'We may update this Privacy Policy from time to time. Material changes will be communicated through the Service or by other appropriate means. Continued use of the Service after updates means the updated policy applies.',
                ),
                const _PolicySection(
                  title: '14. Contact',
                  body:
                      'Seerah Pod Privacy Team\nEmail: privacy@seerahpod.com\nSupport: In-app Help & Support chat',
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
