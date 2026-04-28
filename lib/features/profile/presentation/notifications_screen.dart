import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../data/notification_models.dart';
import 'notifications_providers.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(notificationsControllerProvider);
      if (!state.isLoaded && !state.isLoading) {
        ref.read(notificationsControllerProvider.notifier).syncFromBackend();
      }
    });
  }

  Future<void> _refresh() {
    return ref.read(notificationsControllerProvider.notifier).syncFromBackend();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: state.isLoading || state.unreadCount == 0
                ? null
                : () => controller.markAllRead(),
            child: Text(
              'Mark all read',
              style: TextStyle(
                color: state.unreadCount > 0
                    ? AppColors.glowGreen
                    : AppColors.textSecondary.withOpacity(0.6),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  _PreferencesCard(
                    notificationsEnabled: state.notificationsEnabled,
                    silentMode: state.silentMode,
                    isBusy: state.isLoading,
                    onNotificationsChanged:
                        controller.updateNotificationsEnabled,
                    onSilentModeChanged: controller.updateSilentMode,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Unread: ${state.unreadCount}',
                    style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  if (state.isLoading && !state.isLoaded)
                    const Padding(
                      padding: EdgeInsets.only(top: 36),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.items.isEmpty)
                    _EmptyState(onRetry: _refresh)
                  else
                    ...state.items.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _NotificationCard(
                          item: item,
                          onTap: () async {
                            await controller.markRead(item.id);
                            if (!context.mounted) {
                              return;
                            }
                            context.push('/profile/notifications/${item.id}');
                          },
                        ),
                      ),
                    ),
                  if (state.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        state.error!,
                        style: AppTextStyles.subtitle.copyWith(
                          fontSize: 12,
                          color: const Color(0xFFD07C7C),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreferencesCard extends StatelessWidget {
  final bool notificationsEnabled;
  final bool silentMode;
  final bool isBusy;
  final Future<bool> Function(bool) onNotificationsChanged;
  final Future<bool> Function(bool) onSilentModeChanged;

  const _PreferencesCard({
    required this.notificationsEnabled,
    required this.silentMode,
    required this.isBusy,
    required this.onNotificationsChanged,
    required this.onSilentModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(
          color: AppColors.textSecondary.withOpacity(0.2),
        ),
      ),
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text(
              'Push notifications',
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              'Receive new episode and account alerts.',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
            value: notificationsEnabled,
            activeColor: AppColors.glowGreen,
            onChanged: isBusy ? null : onNotificationsChanged,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text(
              'Silent mode',
              style: AppTextStyles.brandTitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              'Keep notifications in inbox without sound alerts.',
              style: AppTextStyles.subtitle.copyWith(fontSize: 12),
            ),
            value: silentMode,
            activeColor: AppColors.glowGreen,
            onChanged: isBusy ? null : onSilentModeChanged,
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem item;
  final VoidCallback onTap;

  const _NotificationCard({required this.item, required this.onTap});

  String _relativeTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inMinutes < 1) {
      return 'Just now';
    }
    if (diff.inHours < 1) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inDays < 1) {
      return '${diff.inHours}h ago';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    final weeks = (diff.inDays / 7).floor();
    if (weeks < 4) {
      return '${weeks}w ago';
    }
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = item.isRead
        ? Colors.white.withOpacity(0.03)
        : Colors.white.withOpacity(0.06);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: baseColor,
          border: Border.all(
            color: item.isRead
                ? Colors.white.withOpacity(0.05)
                : AppColors.glowGreen.withOpacity(0.25),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LeadingIcon(type: item.type, unread: !item.isRead),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTextStyles.brandTitle.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.message,
                    style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _relativeTime(item.createdAt),
                    style: AppTextStyles.subtitle.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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

class _LeadingIcon extends StatelessWidget {
  final NotificationType type;
  final bool unread;

  const _LeadingIcon({required this.type, required this.unread});

  IconData _iconForType() {
    switch (type) {
      case NotificationType.podcast:
        return Icons.mic_none;
      case NotificationType.premium:
        return Icons.workspace_premium;
      case NotificationType.recommendation:
        return Icons.auto_awesome;
      case NotificationType.system:
        return Icons.notifications_none;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = unread ? AppColors.glowGreen : AppColors.textSecondary;
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.06),
            border: Border.all(
              color: accent.withOpacity(0.4),
            ),
          ),
          child: Icon(
            _iconForType(),
            color: accent.withOpacity(0.9),
            size: 20,
          ),
        ),
        if (unread) ...[
          const SizedBox(height: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.glowGreen.withOpacity(0.9),
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _EmptyState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        children: [
          Icon(
            Icons.notifications_none,
            size: 36,
            color: AppColors.textSecondary.withOpacity(0.7),
          ),
          const SizedBox(height: 10),
          Text(
            'No notifications yet',
            style: AppTextStyles.brandTitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pull down to refresh once new updates are available.',
            textAlign: TextAlign.center,
            style: AppTextStyles.subtitle.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onRetry,
            child: const Text('Refresh'),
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
