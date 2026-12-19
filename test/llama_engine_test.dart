// Runs a real model, so it is skipped unless LLAMA_TEST_MODEL names a .gguf
// file. On macOS, build the framework first and run from the project root:
//   ln -sfn macos/Frameworks/llama.framework llama.framework
//   LLAMA_TEST_MODEL=/path/to/model.gguf flutter test test/llama_engine_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/features/chat/data/services/llama_engine.dart';

void main() {
  final model = Platform.environment['LLAMA_TEST_MODEL'];

  test(
    'remembers the conversation and can be cancelled',
    () async {
      final engine = LlamaEngine();
      addTearDown(engine.dispose);
      await engine.load(model!);

      final chat = <ChatTurn>[
        (
          role: 'user',
          content: 'My name is Priya. Reply with one short sentence.',
        ),
      ];
      final first = await engine.generate(chat, maxTokens: 64).join();
      expect(first.trim(), isNotEmpty);

      chat.addAll([
        (role: 'assistant', content: first),
        (role: 'user', content: 'What is my name? Answer with just the name.'),
      ]);
      final second = await engine.generate(chat, maxTokens: 16).join();
      expect(second, contains('Priya'));

      // Cancelling stops the reply early.
      final pieces = <String>[];
      final sub = engine
          .generate([(role: 'user', content: 'Count from 1 to 500.')])
          .listen(pieces.add);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await sub.cancel();
      final afterCancel =
          await engine.generate([
            (role: 'user', content: 'Say OK.'),
          ], maxTokens: 8).join();
      expect(afterCancel.trim(), isNotEmpty);
      expect(pieces.length, lessThan(500));
    },
    skip: model == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
