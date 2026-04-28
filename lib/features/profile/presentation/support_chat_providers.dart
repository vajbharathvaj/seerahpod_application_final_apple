import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/support_chat_models.dart';

class SupportChatState {
  final bool isLoading;
  final bool isSending;
  final bool isLoaded;
  final SupportTicket? ticket;
  final List<SupportMessage> messages;
  final int unreadCount;
  final String? error;

  const SupportChatState({
    required this.isLoading,
    required this.isSending,
    required this.isLoaded,
    required this.ticket,
    required this.messages,
    required this.unreadCount,
    this.error,
  });

  factory SupportChatState.initial() {
    return const SupportChatState(
      isLoading: false,
      isSending: false,
      isLoaded: false,
      ticket: null,
      messages: [],
      unreadCount: 0,
    );
  }

  SupportChatState copyWith({
    bool? isLoading,
    bool? isSending,
    bool? isLoaded,
    SupportTicket? ticket,
    bool clearTicket = false,
    List<SupportMessage>? messages,
    int? unreadCount,
    String? error,
    bool clearError = false,
  }) {
    return SupportChatState(
      isLoading: isLoading ?? this.isLoading,
      isSending: isSending ?? this.isSending,
      isLoaded: isLoaded ?? this.isLoaded,
      ticket: clearTicket ? null : (ticket ?? this.ticket),
      messages: messages ?? this.messages,
      unreadCount: unreadCount ?? this.unreadCount,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class SupportChatController extends StateNotifier<SupportChatState> {
  final Ref _ref;
  final Random _random = Random();
  Timer? _pollTimer;
  bool _pollingInFlight = false;

  SupportChatController(this._ref) : super(SupportChatState.initial());

  String? _accessTokenOrNull() {
    final token = _ref.read(authControllerProvider).accessToken;
    if (token == null || token.trim().isEmpty) {
      return null;
    }
    return token.trim();
  }

  static int _toInt(dynamic value) {
    if (value is int) {
      return value;
    }
    return int.tryParse((value ?? '').toString()) ?? 0;
  }

  static List<SupportMessage> _sortMessages(List<SupportMessage> rows) {
    final sorted = [...rows];
    sorted.sort((a, b) {
      final timeCompare = a.createdAt.compareTo(b.createdAt);
      if (timeCompare != 0) {
        return timeCompare;
      }
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  static List<SupportMessage> _mergeMessages(
    List<SupportMessage> current,
    List<SupportMessage> incoming,
  ) {
    final byId = <String, SupportMessage>{};
    for (final row in current) {
      byId[row.id] = row;
    }
    for (final row in incoming) {
      byId[row.id] = row;
    }
    return _sortMessages(byId.values.toList(growable: false));
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      _pollDelta();
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> refreshSummary() async {
    final token = _accessTokenOrNull();
    if (token == null) {
      return;
    }
    try {
      final payload = await _ref
          .read(authApiProvider)
          .getUserSupportSummary(accessToken: token);
      state = state.copyWith(
        unreadCount: _toInt(payload['unread_message_count']),
        clearError: true,
      );
    } catch (_) {
      // Summary refresh must never interrupt the screen flow.
    }
  }

  Future<void> initialize({bool force = false}) async {
    if (state.isLoading) {
      return;
    }
    if (state.isLoaded && !force) {
      _startPolling();
      return;
    }

    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return;
    }

    state = state.copyWith(
      isLoading: true,
      clearError: true,
    );

    try {
      final openPayload =
          await _ref.read(authApiProvider).openUserSupportTicket(
                accessToken: token,
              );
      final ticketJson =
          (openPayload['ticket'] as Map?)?.cast<String, dynamic>() ?? const {};
      final ticket = SupportTicket.fromJson(ticketJson);

      final messagesPayload = await _ref.read(authApiProvider).getUserSupportMessages(
            accessToken: token,
            ticketId: ticket.id,
            limit: 30,
            offset: 0,
          );
      final messagesRaw = (messagesPayload['results'] as List?) ?? const [];
      final messages = messagesRaw
          .whereType<Map>()
          .map((row) => SupportMessage.fromJson(row.cast<String, dynamic>()))
          .toList(growable: false);

      state = state.copyWith(
        isLoading: false,
        isLoaded: true,
        ticket: (messagesPayload['ticket'] is Map)
            ? SupportTicket.fromJson(
                (messagesPayload['ticket'] as Map).cast<String, dynamic>(),
              )
            : ticket,
        messages: _sortMessages(messages),
        unreadCount: ticket.userUnreadCount,
        clearError: true,
      );

      await _markReadSilently(token: token, ticketId: ticket.id);
      _startPolling();
      await refreshSummary();
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        error: err.toString(),
      );
    }
  }

  Future<void> manualRefresh() async {
    await initialize(force: true);
  }

  Future<void> _markReadSilently({
    required String token,
    required String ticketId,
  }) async {
    try {
      final payload = await _ref.read(authApiProvider).markUserSupportTicketRead(
            accessToken: token,
            ticketId: ticketId,
          );
      if (payload['ticket'] is Map) {
        final nextTicket =
            SupportTicket.fromJson((payload['ticket'] as Map).cast<String, dynamic>());
        state = state.copyWith(ticket: nextTicket, unreadCount: 0);
      } else {
        state = state.copyWith(
          ticket: state.ticket?.copyWith(userUnreadCount: 0),
          unreadCount: 0,
        );
      }
    } catch (_) {
      // Read marker is best effort.
    }
  }

  Future<void> _pollDelta() async {
    if (_pollingInFlight || state.ticket == null) {
      return;
    }
    final token = _accessTokenOrNull();
    if (token == null) {
      return;
    }

    _pollingInFlight = true;
    try {
      final last = state.messages.isEmpty ? null : state.messages.last.createdAt;
      final payload = await _ref.read(authApiProvider).getUserSupportMessages(
            accessToken: token,
            ticketId: state.ticket!.id,
            limit: 50,
            offset: 0,
            since: last,
          );
      final rawRows = (payload['results'] as List?) ?? const [];
      if (rawRows.isNotEmpty) {
        final incoming = rawRows
            .whereType<Map>()
            .map((row) => SupportMessage.fromJson(row.cast<String, dynamic>()))
            .toList(growable: false);
        final merged = _mergeMessages(state.messages, incoming);
        final nextTicket = payload['ticket'] is Map
            ? SupportTicket.fromJson((payload['ticket'] as Map).cast<String, dynamic>())
            : state.ticket;
        state = state.copyWith(
          messages: merged,
          ticket: nextTicket,
          clearError: true,
        );
        await _markReadSilently(token: token, ticketId: state.ticket!.id);
      }
    } catch (_) {
      // Polling errors are ignored; manual refresh remains available.
    } finally {
      _pollingInFlight = false;
    }
  }

  Future<bool> sendMessage(String rawMessage) async {
    final message = rawMessage.trim();
    if (message.isEmpty) {
      return false;
    }

    final token = _accessTokenOrNull();
    if (token == null) {
      state = state.copyWith(error: 'Not authenticated.');
      return false;
    }
    final ticket = state.ticket;
    if (ticket == null) {
      state = state.copyWith(error: 'Support ticket not ready yet.');
      return false;
    }
    if (ticket.isClosed) {
      state = state.copyWith(error: 'This ticket is closed. Start a new conversation.');
      return false;
    }

    final nonce = _random.nextInt(1 << 31);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final clientMessageId = 'mob-$timestamp-$nonce';
    final optimisticId = 'local-$clientMessageId';
    final optimistic = SupportMessage.pending(
      id: optimisticId,
      ticketId: ticket.id,
      message: message,
      clientMessageId: clientMessageId,
      createdAt: DateTime.now(),
    );

    state = state.copyWith(
      isSending: true,
      messages: _sortMessages([...state.messages, optimistic]),
      clearError: true,
    );

    try {
      final payload = await _ref.read(authApiProvider).sendUserSupportMessage(
            accessToken: token,
            ticketId: ticket.id,
            message: message,
            clientMessageId: clientMessageId,
          );

      final savedTicket = payload['ticket'] is Map
          ? SupportTicket.fromJson((payload['ticket'] as Map).cast<String, dynamic>())
          : ticket;
      final savedMessage = payload['message'] is Map
          ? SupportMessage.fromJson((payload['message'] as Map).cast<String, dynamic>())
          : optimistic.copyWith(isPending: false);

      final replaced = [
        for (final row in state.messages)
          if (row.id == optimisticId) savedMessage else row,
      ];

      state = state.copyWith(
        isSending: false,
        ticket: savedTicket,
        messages: _sortMessages(replaced),
        clearError: true,
      );
      await refreshSummary();
      return true;
    } catch (err) {
      final filtered = [
        for (final row in state.messages)
          if (row.id != optimisticId) row,
      ];
      final errorText = err.toString();
      final closed = errorText.contains('ticket_closed');
      state = state.copyWith(
        isSending: false,
        messages: filtered,
        error: closed
            ? 'This ticket is closed. Start a new conversation to continue.'
            : errorText,
      );
      if (closed) {
        await initialize(force: true);
      }
      return false;
    }
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}

final supportChatControllerProvider =
    StateNotifierProvider<SupportChatController, SupportChatState>((ref) {
  return SupportChatController(ref);
});