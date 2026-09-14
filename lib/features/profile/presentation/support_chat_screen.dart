import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../data/support_chat_models.dart';
import 'support_chat_providers.dart';

class SupportChatScreen extends ConsumerStatefulWidget {
  const SupportChatScreen({super.key});

  @override
  ConsumerState<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends ConsumerState<SupportChatScreen> {
  final TextEditingController _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(supportChatControllerProvider.notifier).initialize();
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    final controller = ref.read(supportChatControllerProvider.notifier);
    controller.stopPolling();
    controller.refreshSummary();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final text = _messageController.text;
    if (text.trim().isEmpty) {
      return;
    }
    final ok = await ref.read(supportChatControllerProvider.notifier).sendMessage(text);
    if (ok && mounted) {
      _messageController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(supportChatControllerProvider);

    return Scaffold(
      body: Stack(
        children: [
          const _BackgroundLayers(),
          SafeArea(
            child: Column(
              children: [
                _Header(
                  ticket: state.ticket,
                  onBack: () {
                    Navigator.of(context).maybePop();
                  },
                ),
                if (state.error != null && state.messages.isNotEmpty)
                  _InlineError(
                    message: state.error!,
                    onDismiss: () {
                      ref.read(supportChatControllerProvider.notifier).manualRefresh();
                    },
                  ),
                Expanded(
                  child: _MessageBody(state: state),
                ),
                _InputBar(
                  controller: _messageController,
                  isSending: state.isSending,
                  isClosed: state.ticket?.isClosed == true,
                  onSend: _handleSend,
                ),
              ],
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

class _Header extends StatelessWidget {
  final SupportTicket? ticket;
  final VoidCallback onBack;

  const _Header({required this.ticket, required this.onBack});

  @override
  Widget build(BuildContext context) {
    String subtitle = 'Typically replies within a day';
    if (ticket?.isClosed == true) {
      subtitle = 'Conversation closed. Start a new chat to continue.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new),
            onPressed: onBack,
          ),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.06),
            ),
            child: const Icon(Icons.support_agent, color: AppColors.textPrimary),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Seerah Pod Support',
                style: AppTextStyles.brandTitle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.subtitle.copyWith(fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBody extends StatelessWidget {
  final SupportChatState state;

  const _MessageBody({required this.state});

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.glowGreen),
      );
    }

    if (state.error != null && state.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.error!,
                textAlign: TextAlign.center,
                style: AppTextStyles.subtitle.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 10),
              Text(
                'Pull down or go back and reopen support chat to retry.',
                textAlign: TextAlign.center,
                style: AppTextStyles.subtitle.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    if (state.messages.isEmpty) {
      return Center(
        child: Text(
          'No messages yet. Send your first message.',
          style: AppTextStyles.subtitle.copyWith(fontSize: 12),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: state.messages.length,
      itemBuilder: (context, index) {
        final row = state.messages[index];
        return _MessageBubble(
          text: row.message,
          isMe: row.isMine,
          time: _formatTime(row.createdAt),
          isPending: row.isPending,
        );
      },
    );
  }

  static String _formatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _MessageBubble extends StatelessWidget {
  final String text;
  final bool isMe;
  final String time;
  final bool isPending;

  const _MessageBubble({
    required this.text,
    required this.isMe,
    required this.time,
    required this.isPending,
  });

  @override
  Widget build(BuildContext context) {
    final bubbleColor = isMe
        ? AppColors.glowGreen.withOpacity(0.2)
        : Colors.white.withOpacity(0.06);
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: const BoxConstraints(maxWidth: 280),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withOpacity(isMe ? 0.06 : 0.04),
              ),
            ),
            child: Text(
              text,
              style: AppTextStyles.subtitle.copyWith(
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Text(
            isPending ? '$time - sending' : time,
            style: AppTextStyles.subtitle.copyWith(fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final bool isClosed;
  final VoidCallback onSend;

  const _InputBar({
    required this.controller,
    required this.isSending,
    required this.isClosed,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Colors.white.withOpacity(0.06),
          border: Border.all(
            color: AppColors.textSecondary.withOpacity(0.25),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !isSending && !isClosed,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  if (!isSending && !isClosed) {
                    onSend();
                  }
                },
                style: AppTextStyles.subtitle.copyWith(
                  fontSize: 12,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: isClosed
                      ? 'Conversation closed'
                      : 'Type your message...',
                  hintStyle: AppTextStyles.subtitle.copyWith(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: (!isSending && !isClosed) ? onSend : null,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (!isSending && !isClosed)
                      ? AppColors.glowGreen.withOpacity(0.9)
                      : Colors.white.withOpacity(0.2),
                ),
                child: isSending
                    ? const Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.black, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _InlineError({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: GestureDetector(
        onTap: onDismiss,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: Colors.red.withOpacity(0.14),
            border: Border.all(color: Colors.red.withOpacity(0.28)),
          ),
          child: Text(
            message,
            style: AppTextStyles.subtitle.copyWith(fontSize: 11),
          ),
        ),
      ),
    );
  }
}