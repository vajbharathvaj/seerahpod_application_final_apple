import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/notification_models.dart';

class NotificationsState {
  final bool isLoading;
  final bool isLoaded;
  final List<NotificationItem> items;
  final int unreadCount;
  final bool notificationsEnabled;
  final bool silentMode;
  final String? error;

  const NotificationsState({
    required this.isLoading,
    required this.isLoaded,
    required this.items,
    required this.unreadCount,
    required this.notificationsEnabled,
    required this.silentMode,
    this.error,
  });

  factory NotificationsState.initial() {
    return const NotificationsState(
      isLoading: false,
      isLoaded: false,
      items: [],
      unreadCount: 0,
      notificationsEnabled: true,
      silentMode: false,
    );
  }

  NotificationsState copyWith({
    bool? isLoading,
    bool? isLoaded,
    List<NotificationItem>? items,
    int? unreadCount,
    bool? notificationsEnabled,
    bool? silentMode,
    String? error,
    bool clearError = false,
  }) {
    return NotificationsState(
      isLoading: isLoading ?? this.isLoading,
      isLoaded: isLoaded ?? this.isLoaded,
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      silentMode: silentMode ?? this.silentMode,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class NotificationsController extends StateNotifier<NotificationsState> {
  final Ref _ref;

  NotificationsController(this._ref) : super(NotificationsState.initial());

  String? _accessTokenOrNull() {
    final token = _ref.read(authControllerProvider).accessToken;
    if (token == null || token.trim().isEmpty) {
      return null;
    }
    return token.trim();
  }

  static int _toInt(dynamic value, int fallback) {
    if (value is int) {
      return value;
    }
    return int.tryParse((value ?? '').toString()) ?? fallback;
  }

  static bool _toBool(dynamic value, bool fallback) {
    if (value is bool) {
      return value;
    }
    final raw = (value ?? '').toString().trim().toLowerCase();
    if (raw == 'true' || raw == '1' || raw == 'yes' || raw == 'on') {
      return true;
    }
    if (raw == 'false' || raw == '0' || raw == 'no' || raw == 'off') {
      return false;
    }
    return fallback;
  }

  List<NotificationItem> _sortByNewest(List<NotificationItem> items) {
    final sorted = [...items];
    sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sorted;
  }

  Future<void> syncFromBackend({bool unreadOnly = false}) async {
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final settingsJson =
          await _ref.read(authApiProvider).getUserSettings(accessToken: token);
      final notificationsJson =
          await _ref.read(authApiProvider).getUserNotifications(
                accessToken: token,
                unreadOnly: unreadOnly,
              );

      final rowsRaw = (notificationsJson['results'] as List?) ?? const [];
      final rows = rowsRaw
          .whereType<Map>()
          .map((row) => NotificationItem.fromJson(row.cast<String, dynamic>()))
          .toList(growable: false);

      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        items: _sortByNewest(rows),
        unreadCount: _toInt(notificationsJson['unread_count'],
            rows.where((item) => !item.isRead).length),
        notificationsEnabled:
            _toBool(settingsJson['notifications_enabled'], true),
        silentMode: _toBool(settingsJson['silent_mode'], false),
        clearError: true,
      );
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
    }
  }

  Future<NotificationItem?> fetchById(String id) async {
    for (final item in state.items) {
      if (item.id == id) {
        return item;
      }
    }
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return null;
    }
    try {
      final detail = await _ref.read(authApiProvider).getUserNotificationDetail(
            accessToken: token,
            notificationId: id,
          );
      final item = NotificationItem.fromJson(detail);
      final updated = _sortByNewest([
        item,
        for (final existing in state.items)
          if (existing.id != item.id) existing,
      ]);
      state = state.copyWith(
        items: updated,
        unreadCount: updated.where((row) => !row.isRead).length,
        clearError: true,
      );
      return item;
    } catch (err) {
      state = state.copyWith(error: err.toString());
      return null;
    }
  }

  Future<bool> markRead(String id) async {
    final itemIndex = state.items.indexWhere((item) => item.id == id);
    if (itemIndex < 0) {
      return false;
    }
    final current = state.items[itemIndex];
    if (current.isRead) {
      return true;
    }

    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }

    final previousItems = state.items;
    final previousUnreadCount = state.unreadCount;
    final optimistic = [
      for (final item in state.items)
        if (item.id == id)
          item.copyWith(isRead: true, readAt: DateTime.now())
        else
          item,
    ];
    state = state.copyWith(
      items: optimistic,
      unreadCount: optimistic.where((item) => !item.isRead).length,
      clearError: true,
    );

    try {
      final saved = await _ref.read(authApiProvider).updateUserNotification(
        accessToken: token,
        notificationId: id,
        patch: const {'is_read': true},
      );
      final savedItem = NotificationItem.fromJson(saved);
      final merged = [
        for (final item in optimistic)
          if (item.id == id) savedItem else item,
      ];
      state = state.copyWith(
        items: _sortByNewest(merged),
        unreadCount: merged.where((item) => !item.isRead).length,
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        items: previousItems,
        unreadCount: previousUnreadCount,
        error: err.toString(),
      );
      return false;
    }
  }

  Future<bool> markAllRead() async {
    if (state.items.isEmpty || state.unreadCount == 0) {
      return true;
    }
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }

    final now = DateTime.now();
    final optimistic = [
      for (final item in state.items)
        if (!item.isRead) item.copyWith(isRead: true, readAt: now) else item,
    ];
    state = state.copyWith(
      isLoading: true,
      items: optimistic,
      unreadCount: 0,
      clearError: true,
    );
    try {
      await _ref.read(authApiProvider).markAllUserNotificationsRead(
            accessToken: token,
          );
      state =
          state.copyWith(isLoading: false, items: optimistic, unreadCount: 0);
      return true;
    } catch (err) {
      state = state.copyWith(isLoading: false, error: err.toString());
      await syncFromBackend();
      return false;
    }
  }

  Future<bool> _updatePreferencePatch(Map<String, dynamic> patch) async {
    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }

    final optimisticNotificationsEnabled =
        patch.containsKey('notifications_enabled')
            ? patch['notifications_enabled'] == true
            : state.notificationsEnabled;
    final optimisticSilentMode = patch.containsKey('silent_mode')
        ? patch['silent_mode'] == true
        : state.silentMode;

    state = state.copyWith(
      isLoading: true,
      notificationsEnabled: optimisticNotificationsEnabled,
      silentMode: optimisticSilentMode,
      clearError: true,
    );
    try {
      final settings = await _ref.read(authApiProvider).updateUserSettings(
            accessToken: token,
            patch: patch,
          );
      state = state.copyWith(
        isLoading: false,
        notificationsEnabled: _toBool(
            settings['notifications_enabled'], optimisticNotificationsEnabled),
        silentMode: _toBool(settings['silent_mode'], optimisticSilentMode),
        clearError: true,
      );
      return true;
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        notificationsEnabled: optimisticNotificationsEnabled,
        silentMode: optimisticSilentMode,
        error: err.toString(),
      );
      return false;
    }
  }

  Future<bool> updateNotificationsEnabled(bool enabled) {
    return _updatePreferencePatch({'notifications_enabled': enabled});
  }

  Future<bool> updateSilentMode(bool enabled) {
    return _updatePreferencePatch({'silent_mode': enabled});
  }
}

final notificationsControllerProvider =
    StateNotifierProvider<NotificationsController, NotificationsState>((ref) {
  return NotificationsController(ref);
});
