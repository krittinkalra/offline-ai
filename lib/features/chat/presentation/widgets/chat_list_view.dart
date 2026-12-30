import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';
import '../../domain/entities/message.dart';
import 'message_bubble.dart';

class ChatListView extends StatelessWidget {
  final bool isReady;
  final List<Message> messages;
  final String currentResponse;
  final ScrollController scrollController;
  final ColorScheme colorScheme;
  final bool isChatFinished;

  const ChatListView({
    super.key,
    required this.isReady,
    required this.messages,
    required this.currentResponse,
    required this.scrollController,
    required this.colorScheme,
    required this.isChatFinished,
  });

  @override
  Widget build(BuildContext context) {
    if (!isReady) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              color: colorScheme.primary,
              strokeWidth: 3,
            ),
            const SizedBox(height: 20),
            Text(
              'Loading conversation...',
              style: TextStyle(
                fontSize: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    } else if (messages.isEmpty && currentResponse.isEmpty) {
      return _buildEmptyChatView(colorScheme);
    } else {
      return ListView.builder(
        controller: scrollController,
        padding: const EdgeInsets.only(top: 16, bottom: 20),
        itemCount: messages.length + (currentResponse.isNotEmpty ? 1 : 0),
        itemBuilder: (context, index) {
          final Widget bubble;
          if (index == messages.length && currentResponse.isNotEmpty) {
            // Show the current streaming response
            bubble = MessageBubble(
              message: Message(
                content: currentResponse,
                role: MessageRole.assistant,
                timestamp: DateTime.now(),
              ),
              isTyping: !isChatFinished,
            );
          } else if (index < messages.length) {
            // Show existing messages
            bubble = MessageBubble(message: messages[index]);
          } else {
            return const SizedBox.shrink(); // Should not happen
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppConstants.chatMaxWidth,
              ),
              child: bubble,
            ),
          );
        },
      );
    }
  }

  Widget _buildEmptyChatView(ColorScheme colorScheme) {
    // Wrap the Center widget with SingleChildScrollView
    return SingleChildScrollView(
      child: Center(
        child: Padding(
          // Add padding to prevent sticking to edges when scrolling
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chat_outlined,
                  size: 72,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Start a conversation',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Type a message to begin chatting',
                style: TextStyle(
                  fontSize: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
