import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../paywall/playback_paywall_listener.dart';
import '../routing/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'mini_player.dart';

class AppShell extends ConsumerWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.toString();
    final showMiniPlayer = !location.startsWith(AppRoutes.player);
    return PlaybackPaywallListener(
      child: Scaffold(
        body: Stack(
          children: [
            child,
            if (showMiniPlayer) const MiniPlayer(),
          ],
        ),
        bottomNavigationBar: const _BottomNav(),
      ),
    );
  }
}

class _BottomNav extends ConsumerWidget {
  const _BottomNav();

  bool _isActive(String location, String route) {
    if (route == AppRoutes.home) {
      return location == AppRoutes.home || location == '/';
    }
    return location.startsWith(route);
  }

  Future<void> _onNavigate(
    BuildContext context,
    WidgetRef _, {
    required String route,
  }) async {
    if (!context.mounted) {
      return;
    }
    context.go(route);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.toString();
    return SafeArea(
      top: false,
      left: false,
      right: false,
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.78),
          border: Border(
            top: BorderSide(
              color: Colors.white.withOpacity(0.05),
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _NavItem(
              icon: Icons.home,
              label: 'Home',
              active: _isActive(location, AppRoutes.home),
              onTap: () => _onNavigate(context, ref, route: AppRoutes.home),
            ),
            _NavItem(
              icon: Icons.search,
              label: 'Search',
              active: _isActive(location, AppRoutes.search),
              onTap: () => _onNavigate(context, ref, route: AppRoutes.search),
            ),
            _NavItem(
              icon: Icons.library_music,
              label: 'Library',
              active: _isActive(location, AppRoutes.library),
              onTap: () => _onNavigate(context, ref, route: AppRoutes.library),
            ),
            _NavItem(
              icon: Icons.person_outline,
              label: 'Profile',
              active: _isActive(location, AppRoutes.profile),
              onTap: () => _onNavigate(context, ref, route: AppRoutes.profile),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.iconActive : AppColors.iconInactive;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 11,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
