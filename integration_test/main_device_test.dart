// Two-device test, main side: run on a second device while
// helper_device_test.dart (or test/helper_process_test.dart) runs on the
// first. The iOS simulator can't run llama.cpp; use a Mac or a real device:
//   flutter test integration_test/main_device_test.dart -d <simulator> \
//     --dart-define=PAIR_CODE=<code> --dart-define=MODEL=<path to .gguf> \
//     [--dart-define=ADDRESS=<helper address>]
// Pairs (after a wrong code), chats on two devices, then checks the chat
// carries on alone when the helper stops sharing.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:llm_cpp_chat_app/core/di/injection_container.dart';
import 'package:llm_cpp_chat_app/features/chat/domain/entities/message.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/bloc/chat_bloc.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/bloc/chat_state.dart';
import 'package:llm_cpp_chat_app/features/chat/presentation/widgets/message_input_area.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/helper_session.dart';
import 'package:llm_cpp_chat_app/main.dart' as app;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'steps.dart';

const code = String.fromEnvironment('PAIR_CODE');
const model = String.fromEnvironment('MODEL');

/// Pair by address instead of Bonjour discovery (e.g. "127.0.0.1" when the
/// helper runs on the same Mac as a simulator).
const address = String.fromEnvironment('ADDRESS');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Saves the app's current frame to Documents/shots/<name>.png. (Works on a
  // locked Mac, where a screen capture would be black.)
  Future<void> shot(WidgetTester t, String name) async {
    await t.pump();
    final view = t.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final image = await layer.toImage(view.paintBounds, pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/shots/$name.png');
      await file.create(recursive: true);
      await file.writeAsBytes(png!.buffer.asUint8List());
      // ignore: avoid_print
      print('SHOT:${file.path}');
    });
  }

  /// Sends [message] and returns the assistant's reply, read from the chat
  /// state once the send button is back.
  Future<String> ask(WidgetTester t, String message) async {
    final chat = BlocProvider.of<ChatBloc>(
      t.element(find.byType(MessageInputArea)),
    );
    int count() {
      final state = chat.state;
      return state is ChatLoaded ? state.messages.length : 0;
    }

    final before = count();
    // ignore: avoid_print
    print('ASK ${DateTime.now().toIso8601String()}: $message');
    // Click into the field first, like a person would: the app unfocuses
    // it after each message.
    await t.tap(find.byType(TextField));
    await t.pump();
    await t.enterText(find.byType(TextField), message);
    await t.tap(find.byIcon(Icons.send_rounded));
    // Done once both the message and the whole reply are in the chat.
    await waitFor(
      t,
      () =>
          chat.state is ChatError ||
          (count() >= before + 2 &&
              find.byIcon(Icons.send_rounded).evaluate().isNotEmpty),
      'the reply to "$message"',
      timeout: const Duration(minutes: 3),
    );
    final state = chat.state;
    if (state is ChatError) fail('Chat error: ${state.message}');
    final messages = (state as ChatLoaded).messages;
    expect(messages.last.role, MessageRole.assistant);
    // ignore: avoid_print
    print(
      'REPLY ${DateTime.now().toIso8601String()}: ${messages.last.content}',
    );
    // Let the chat re-enable its input before the next message.
    await settle(t);
    return messages.last.content;
  }

  testWidgets('chats with a model split across a helper', (t) async {
    expect(code, isNotEmpty, reason: 'pass --dart-define=PAIR_CODE=...');
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs
      ..setBool('onboarding_complete', true)
      ..setString('MODEL_PATH_KEY', model);
    // The app installs its own error screen; put the test's back afterwards.
    final errorBuilder = ErrorWidget.builder;
    app.main();
    await settle(t);

    await openMultipleDevices(t);
    final session = sl<HelperSession>();
    // Opens the pairing dialog and enters [pairingCode].
    Future<void> pair(String pairingCode) async {
      if (address.isEmpty) {
        await t.tap(find.text('Pair').first);
        await settle(t);
        await t.enterText(find.byType(TextField), pairingCode);
      } else {
        await t.tap(find.text('Add by address'));
        await settle(t);
        await t.enterText(find.byType(TextField).at(0), address);
        await t.enterText(find.byType(TextField).at(1), pairingCode);
      }
      await shot(t, 'pairing_dialog');
      await t.tap(find.widgetWithText(FilledButton, 'Pair').last);
    }

    if (address.isEmpty) {
      await waitFor(
        t,
        () => session.found.isNotEmpty,
        'a helper on the network',
      );
    }
    await t.pump();
    await shot(t, '1_multiple_devices');

    // A wrong code is refused.
    await pair(code == '000000' ? '111111' : '000000');
    await waitFor(
      t,
      () => find.text('Wrong pairing code.').evaluate().isNotEmpty,
      'the wrong-code message',
    );
    expect(session.links, isEmpty);

    await pumpFor(t, const Duration(seconds: 5));
    await pair(code);
    await waitFor(t, () => session.links.isNotEmpty, 'pairing');
    await settle(t);
    await shot(t, '2_paired');

    // Back to the chat.
    await t.pageBack();
    await settle(t);
    await t.pageBack();
    await settle(t);

    final sum = await ask(t, 'What is 2 + 3? Reply with just the number.');
    expect(sum, contains('5'));
    expect(session.split.value, hasLength(2));
    expect(find.byTooltip('Running on 2 devices'), findsOneWidget);
    await shot(t, '3_chat_two_devices');

    await ask(t, 'My name is Priya. Say hello to me in one short sentence.');
    final name = await ask(t, 'What is my name? Answer with just the name.');
    expect(name, contains('Priya'));

    // The helper stops sharing 4 min after the first connection.
    await waitFor(
      t,
      () => session.links.isEmpty,
      'the helper to stop sharing',
      timeout: const Duration(minutes: 6),
    );
    await settle(t);
    expect(find.byTooltip('Running on 2 devices'), findsNothing);
    final alone = await ask(t, 'What is 4 + 4? Reply with just the number.');
    expect(alone, contains('8'));
    expect(session.split.value.map((d) => d.name), ['This device']);
    await shot(t, '4_after_helper_left');
    ErrorWidget.builder = errorBuilder;
  }, timeout: const Timeout(Duration(minutes: 20)));
}
