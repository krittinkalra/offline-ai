// Two messages in a row on this device alone; the second needs the first.
//   flutter test integration_test/chat_memory_test.dart -d macos \
//     --dart-define=MODEL=<path to .gguf readable by the app>
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:llm_cpp_chat_app/features/chat/domain/entities/message.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/bloc/chat_bloc.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/bloc/chat_state.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/widgets/message_input_area.dart';
import 'package:llm_cpp_chat_app/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

import 'steps.dart';

const model = String.fromEnvironment('MODEL');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('remembers the conversation', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs
      ..setBool('onboarding_complete', true)
      ..setString('MODEL_PATH_KEY', model);
    app.main();
    await settle(t);

    final chat = BlocProvider.of<ChatBloc>(
      t.element(find.byType(MessageInputArea)),
    );
    Future<String> ask(String message) async {
      int count() => switch (chat.state) {
        ChatLoaded(:final messages) => messages.length,
        _ => 0,
      };
      final before = count();
      // ignore: avoid_print
      print(
        'ASK ${DateTime.now()}: $message (state ${chat.state.runtimeType}, $before messages)',
      );
      // Click into the field first, like a person would: the app unfocuses
      // it after each message.
      await t.tap(find.byType(TextField));
      await t.pump();
      await t.enterText(find.byType(TextField), message);
      await t.tap(find.byIcon(Icons.send_rounded));
      await waitFor(
        t,
        () =>
            chat.state is ChatError ||
            (count() >= before + 2 &&
                find.byIcon(Icons.send_rounded).evaluate().isNotEmpty),
        'the reply',
        timeout: const Duration(minutes: 3),
      );
      final state = chat.state;
      if (state is ChatError) fail('Chat error: ${state.message}');
      final last = (state as ChatLoaded).messages.last;
      await settle(t);
      // ignore: avoid_print
      print('REPLY ${DateTime.now()}: ${last.role} ${last.content}');
      expect(last.role, MessageRole.assistant);
      return last.content;
    }

    await ask('My name is Priya. Say hello to me in one short sentence.');
    expect(
      await ask('What is my name? Answer with just the name.'),
      contains('Priya'),
    );
  }, timeout: const Timeout(Duration(minutes: 6)));
}
