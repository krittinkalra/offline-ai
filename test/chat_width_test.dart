import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/core/constants/app_constants.dart';
import 'package:llm_cpp_chat_app/features/chat/domain/entities/message.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/widgets/chat_list_view.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/widgets/message_bubble.dart';

void main() {
  testWidgets('chat stays readable in a wide window', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatListView(
            isReady: true,
            messages: [
              Message(
                content: 'A long reply ' * 60,
                role: MessageRole.assistant,
                timestamp: DateTime(2026),
              ),
            ],
            currentResponse: '',
            scrollController: ScrollController(),
            colorScheme: ThemeData.light().colorScheme,
            isChatFinished: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bubble = tester.getRect(find.byType(MessageBubble));
    expect(bubble.width, lessThanOrEqualTo(AppConstants.chatMaxWidth));
    expect(bubble.center.dx, closeTo(800, 1));
  });
}
