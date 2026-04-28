import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../data/notification_models.dart';
import 'notifications_providers.dart';

class NotificationDetailScreen extends ConsumerStatefulWidget {
  final String notificationId;

  const NotificationDetailScreen({
    super.key,
    required this.notificationId,
  });

  @override
  ConsumerState<NotificationDetailScreen> createState() =>
      _NotificationDetailScreenState();
}

class _NotificationDetailScreenState
    extends ConsumerState<NotificationDetailScreen> {
  late Future<NotificationItem?> _itemFuture;

  @override
  void initState() {
    super.initState();
    _itemFuture = _load();
  }

  Future<NotificationItem?> _load() async {
    final controller = ref.read(notificationsControllerProvider.notifier);
    final item = await controller.fetchById(widget.notificationId);
    if (item != null && !item.isRead) {
      await controller.markRead(widget.notificationId);
      return controller.fetchById(widget.notificationId);
    }
    return item;
  }

  String _formatDate(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} '
        '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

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
        title: const Text('Notification'),
      ),
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: FutureBuilder<NotificationItem?>(
                  future: _itemFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const CircularProgressIndicator();
                    }

                    final item = snapshot.data;
                    if (item == null) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Notification not found',
                            style:
                                AppTextStyles.subtitle.copyWith(fontSize: 14),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _itemFuture = _load();
                              });
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      );
                    }

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _DetailIcon(type: item.type),
                        const SizedBox(height: 18),
                        Text(
                          item.title,
                          style: AppTextStyles.brandTitle.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          item.message,
                          style: AppTextStyles.subtitle.copyWith(fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _formatDate(item.createdAt),
                          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
                        ),
                        if (item.actionLabel != null) ...[
                          const SizedBox(height: 22),
                          _PrimaryButton(
                            label: item.actionLabel!,
                            onPressed: () {
                              final route = (item.actionRoute ?? '').trim();
                              if (route.isNotEmpty) {
                                context.push(route);
                                return;
                              }
                              if (item.type == NotificationType.premium) {
                                context.push(AppRoutes.subscription);
                                return;
                              }
                              context.pop();
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailIcon extends StatelessWidget {
  final NotificationType type;

  const _DetailIcon({required this.type});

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
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(0.06),
        border: Border.all(
          color: AppColors.glowGreen.withOpacity(0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.glowGreen.withOpacity(0.2),
            blurRadius: 16,
          ),
        ],
      ),
      child: Icon(
        _iconForType(),
        color: AppColors.glowGreen.withOpacity(0.9),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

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
