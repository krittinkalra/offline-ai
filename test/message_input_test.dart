import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/widgets/message_input_area.dart';

// Runs on a Mac, so the input behaves as on a computer.
void main() {
  late TextEditingController controller;
  late int sent;

  Future<void> pumpInput(WidgetTester tester) async {
    controller = TextEditingController();
    sent = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageInputArea(
            messageController: controller,
            focusNode: FocusNode(),
            isLoading: false,
            isActive: true,
            isChatFinished: true,
            onSendMessage: () => sent++,
            colorScheme: ThemeData.light().colorScheme,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Hello');
  }

  testWidgets('Enter sends', (tester) async {
    await pumpInput(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(sent, 1);
  });

  testWidgets('Shift+Enter does not send', (tester) async {
    await pumpInput(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(sent, 0);
  });

  testWidgets('Enter with an empty box does nothing', (tester) async {
    await pumpInput(tester);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(sent, 0);
  });
}
