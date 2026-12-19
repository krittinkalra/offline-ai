import 'dart:async';
import '../entities/message.dart';

abstract class LocalModelServiceInterface {
  Stream<String> get responseStream;
  bool get isModelLoaded;

  Future<bool> loadModel(String modelPath);
  Future<void> cancelCurrentRequest();

  /// Streams the reply to the chat so far, which ends with the user's message.
  Future<void> sendMessages(List<Message> messages);
  void dispose();
}
