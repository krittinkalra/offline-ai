// Splits a real model between this device and a helper in the same process,
// over the pairing proxy. Skipped unless LLAMA_TEST_MODEL names a .gguf file;
// see llama_engine_test.dart for how to run it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/features/chat/data/services/llama_engine.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/helper_session.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/pairing.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/share_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final model = Platform.environment['LLAMA_TEST_MODEL'];

  test(
    'runs a model split across a paired helper',
    () async {
      final share = ShareService();
      addTearDown(share.stop);
      await share.start();
      expect(share.isSharing, isTrue, reason: share.error);
      final helper = HelperDevice(
        name: 'Test helper',
        host: '127.0.0.1',
        port: share.port!,
      );

      final session = HelperSession();
      final wrong = share.code == '000000' ? '111111' : '000000';
      await expectLater(
        session.add(helper, wrong),
        throwsA(isA<PairingException>()),
      );
      await session.add(helper, share.code!);
      expect(session.links, hasLength(1));

      final engine = LlamaEngine();
      addTearDown(engine.dispose);
      final split = await engine.load(
        model!,
        helpers: [
          (endpoint: session.links.single.endpoint, name: 'Test helper'),
        ],
      );
      expect(split.map((d) => d.name), ['This device', 'Test helper']);
      expect(split.last.share, greaterThan(0));

      final reply =
          await engine.generate([
            (role: 'user', content: 'What is 2 + 3? Reply with the number.'),
          ], maxTokens: 16).join();
      expect(reply, contains('5'));

      // A longer reply, and a second message reusing the cache.
      final story = await engine
          .generate([
            (role: 'user', content: 'Name three colours, comma separated.'),
          ], maxTokens: 32)
          .join()
          .timeout(const Duration(minutes: 2));
      // ignore: avoid_print
      print('LONGER REPLY: $story');
      expect(story.split(',').length, greaterThanOrEqualTo(2));
      expect(share.connectedTo, isNotNull);
    },
    skip: model == null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
