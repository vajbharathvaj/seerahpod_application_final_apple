enum NotificationType {
  podcast,
  premium,
  recommendation,
  system,
}

NotificationType _typeFromRaw(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'podcast':
      return NotificationType.podcast;
    case 'premium':
      return NotificationType.premium;
    case 'recommendation':
      return NotificationType.recommendation;
    default:
      return NotificationType.system;
  }
}

class NotificationItem {
  final String id;
  final NotificationType type;
  final String title;
  final String message;
  final String? actionLabel;
  final String? actionRoute;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime? readAt;
  final bool isRead;

  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.actionRoute,
    required this.metadata,
    required this.createdAt,
    required this.readAt,
    required this.isRead,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final createdRaw = (json['created_at'] ?? '').toString();
    final readRaw = (json['read_at'] ?? '').toString();
    final createdAt =
        DateTime.tryParse(createdRaw)?.toLocal() ?? DateTime.now();
    final parsedReadAt =
        readRaw.isEmpty ? null : DateTime.tryParse(readRaw)?.toLocal();

    return NotificationItem(
      id: (json['id'] ?? '').toString(),
      type: _typeFromRaw((json['type'] ?? '').toString()),
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      actionLabel: (json['action_label'] ?? '').toString().trim().isEmpty
          ? null
          : (json['action_label'] ?? '').toString().trim(),
      actionRoute: (json['action_route'] ?? '').toString().trim().isEmpty
          ? null
          : (json['action_route'] ?? '').toString().trim(),
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      createdAt: createdAt,
      readAt: parsedReadAt,
      isRead: json['is_read'] == true || parsedReadAt != null,
    );
  }

  NotificationItem copyWith({
    bool? isRead,
    DateTime? readAt,
    bool clearReadAt = false,
  }) {
    return NotificationItem(
      id: id,
      type: type,
      title: title,
      message: message,
      actionLabel: actionLabel,
      actionRoute: actionRoute,
      metadata: metadata,
      createdAt: createdAt,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
      isRead: isRead ?? this.isRead,
    );
  }
}
