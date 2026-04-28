enum SupportTicketStatus {
  open,
  inProgress,
  closed,
}

SupportTicketStatus _ticketStatusFromRaw(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'in_progress':
      return SupportTicketStatus.inProgress;
    case 'closed':
      return SupportTicketStatus.closed;
    case 'open':
    default:
      return SupportTicketStatus.open;
  }
}

enum SupportSenderType {
  user,
  admin,
}

SupportSenderType _senderTypeFromRaw(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'admin':
      return SupportSenderType.admin;
    case 'user':
    default:
      return SupportSenderType.user;
  }
}

class SupportTicket {
  final String id;
  final String subject;
  final SupportTicketStatus status;
  final String priority;
  final DateTime? lastMessageAt;
  final DateTime? closedAt;
  final int userUnreadCount;
  final int adminUnreadCount;

  const SupportTicket({
    required this.id,
    required this.subject,
    required this.status,
    required this.priority,
    required this.lastMessageAt,
    required this.closedAt,
    required this.userUnreadCount,
    required this.adminUnreadCount,
  });

  bool get isClosed => status == SupportTicketStatus.closed;

  SupportTicket copyWith({
    String? id,
    String? subject,
    SupportTicketStatus? status,
    String? priority,
    DateTime? lastMessageAt,
    bool clearLastMessageAt = false,
    DateTime? closedAt,
    bool clearClosedAt = false,
    int? userUnreadCount,
    int? adminUnreadCount,
  }) {
    return SupportTicket(
      id: id ?? this.id,
      subject: subject ?? this.subject,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      lastMessageAt: clearLastMessageAt
          ? null
          : (lastMessageAt ?? this.lastMessageAt),
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      userUnreadCount: userUnreadCount ?? this.userUnreadCount,
      adminUnreadCount: adminUnreadCount ?? this.adminUnreadCount,
    );
  }

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    final lastMessageAtRaw = (json['last_message_at'] ?? '').toString();
    final closedAtRaw = (json['closed_at'] ?? '').toString();
    return SupportTicket(
      id: (json['id'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      status: _ticketStatusFromRaw((json['status'] ?? '').toString()),
      priority: (json['priority'] ?? '').toString(),
      lastMessageAt: lastMessageAtRaw.isEmpty
          ? null
          : DateTime.tryParse(lastMessageAtRaw)?.toLocal(),
      closedAt: closedAtRaw.isEmpty
          ? null
          : DateTime.tryParse(closedAtRaw)?.toLocal(),
      userUnreadCount: _toInt(json['user_unread_count']),
      adminUnreadCount: _toInt(json['admin_unread_count']),
    );
  }

  static int _toInt(dynamic value) {
    if (value is int) {
      return value;
    }
    return int.tryParse((value ?? '').toString()) ?? 0;
  }
}

class SupportMessage {
  final String id;
  final String ticketId;
  final SupportSenderType senderType;
  final String? senderUserId;
  final String message;
  final DateTime createdAt;
  final String? clientMessageId;
  final bool isPending;

  const SupportMessage({
    required this.id,
    required this.ticketId,
    required this.senderType,
    required this.senderUserId,
    required this.message,
    required this.createdAt,
    required this.clientMessageId,
    required this.isPending,
  });

  bool get isMine => senderType == SupportSenderType.user;

  factory SupportMessage.fromJson(Map<String, dynamic> json) {
    final createdAtRaw = (json['created_at'] ?? '').toString();
    return SupportMessage(
      id: (json['id'] ?? '').toString(),
      ticketId: (json['ticket_id'] ?? '').toString(),
      senderType: _senderTypeFromRaw((json['sender_type'] ?? '').toString()),
      senderUserId: (json['sender_user_id'] ?? '').toString().trim().isEmpty
          ? null
          : (json['sender_user_id'] ?? '').toString().trim(),
      message: (json['message'] ?? '').toString(),
      createdAt: DateTime.tryParse(createdAtRaw)?.toLocal() ?? DateTime.now(),
      clientMessageId: (json['client_message_id'] ?? '').toString().trim().isEmpty
          ? null
          : (json['client_message_id'] ?? '').toString().trim(),
      isPending: false,
    );
  }

  factory SupportMessage.pending({
    required String id,
    required String ticketId,
    required String message,
    required String clientMessageId,
    required DateTime createdAt,
  }) {
    return SupportMessage(
      id: id,
      ticketId: ticketId,
      senderType: SupportSenderType.user,
      senderUserId: null,
      message: message,
      createdAt: createdAt,
      clientMessageId: clientMessageId,
      isPending: true,
    );
  }

  SupportMessage copyWith({
    String? id,
    String? ticketId,
    SupportSenderType? senderType,
    String? senderUserId,
    String? message,
    DateTime? createdAt,
    String? clientMessageId,
    bool? isPending,
  }) {
    return SupportMessage(
      id: id ?? this.id,
      ticketId: ticketId ?? this.ticketId,
      senderType: senderType ?? this.senderType,
      senderUserId: senderUserId ?? this.senderUserId,
      message: message ?? this.message,
      createdAt: createdAt ?? this.createdAt,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      isPending: isPending ?? this.isPending,
    );
  }
}
