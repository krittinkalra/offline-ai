import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:llm_cpp_chat_app/features/chat/data/services/local_model_service_impl.dart';
import 'package:llm_cpp_chat_app/features/chat/domain/usecases/update_chat_history.dart';

import '../../../../core/constants/model_type.dart';
import '../../../../core/usecases/usecase.dart';
import '../../domain/entities/message.dart';
import '../../domain/services/local_model_service_interface.dart';
import '../../domain/usecases/clear_chat_history.dart';
import '../../domain/usecases/get_chat_history.dart';
import '../../domain/usecases/send_message.dart';
import 'chat_event.dart';
import 'chat_state.dart';

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  final GetChatHistory getChatHistory;
  final SendMessage sendMessage;
  final ClearChatHistory clearChatHistory;
  final UpdateChatHistory updateChatHistory;
  final LocalModelServiceInterface modelService;

  ModelType _currentModelType = ModelType.local;
  String? _modelPath;
  String? _currentModelAPIKey;
  String? _currentModelName;
  StreamSubscription? _modelResponseSubscription;

  ChatBloc({
    required this.getChatHistory,
    required this.sendMessage,
    required this.clearChatHistory,
    required this.updateChatHistory,
    required this.modelService,
  }) : super(ChatInitial()) {
    on<GetChatHistoryEvent>(_onGetChatHistory);
    on<SendMessageEvent>(_onSendMessage);
    on<MessageStreamingEvent>(_onMessageStreaming);
    on<ClearChatEvent>(_onClearChat);
    on<SwitchModelTypeEvent>(_onSwitchModelType);
    on<InitializeModelEvent>(_onInitializeModel);
    on<CompleteResponseEvent>(_onCompleteResponse);
    on<SubscriptionErrorEvent>(_onSubscriptionError);
    on<HideInitializationEvent>(_onHideInitialization);

    // Subscribe to model responses
    _subscribeToModelResponses();
  }

  bool _isFirstToken = true;

  void _subscribeToModelResponses() {
    _modelResponseSubscription?.cancel();
    _modelResponseSubscription = modelService.responseStream.listen(
      (response) {
        // Check if this is the completion marker (may include newlines)
        if (response.trim() == LocalModelServiceImpl.completionMarker ||
            response.contains(LocalModelServiceImpl.completionMarker)) {
          // Signal that the response is complete
          add(CompleteResponseEvent());
          _isFirstToken = true; // Reset for next message
          return;
        }
        
        // Hide initialization indicator on first token
        if (_isFirstToken && state is ChatLoaded) {
          final currentState = state as ChatLoaded;
          if (currentState.isInitializing) {
            add(HideInitializationEvent());
          }
          _isFirstToken = false;
        }
        
        // Stream tokens as they come in
        add(MessageStreamingEvent(token: response));
      },
      onError: (error) {
        _isFirstToken = true; // Reset on error
        add(SubscriptionErrorEvent(error: error.toString()));
      },
    );
  }

  Future<void> _onInitializeModel(
    InitializeModelEvent event,
    Emitter<ChatState> emit,
  ) async {
    // Always ensure we emit a state, even if something goes wrong
    try {
      emit(ChatLoading());

      _modelPath = event.modelPath;
      
      // Validate model path before attempting to load
      if (event.modelPath.isEmpty) {
        emit(const ChatError(
          message: 'Model path is empty. Please select a valid model.',
          messages: [],
        ));
        return;
      }

      // Add timeout to prevent UI from getting stuck in loading state
      // Use a longer timeout for large models
      final success = await modelService.loadModel(event.modelPath)
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () {
              print('Model loading timed out after 60 seconds');
              return false;
            },
          );

      if (success) {
        // Load chat history after successful model load
        final result = await getChatHistory(NoParams());

        result.fold(
          (failure) =>
              emit(ChatError(message: failure.toString(), messages: const [])),
          (messages) {
            emit(ChatLoaded(messages: messages, modelType: _currentModelType));
            print('Messages - $messages');
          },
        );
      } else {
        emit(const ChatError(
          message: 'Failed to load model. Please check if the model file exists and is valid. If the issue persists, try restarting the app.',
          messages: [],
        ));
      }
    } on TimeoutException catch (e) {
      // Handle timeout specifically
      print('Model initialization timed out: $e');
      emit(ChatError(
        message: 'Model loading timed out. The model file might be too large or corrupted. Please try selecting a different model or restarting the app.',
        messages: const [],
      ));
    } catch (e, stackTrace) {
      // Log the full error for debugging
      print('Error initializing model: $e');
      print('Stack trace: $stackTrace');
      
      String errorMessage = 'Error initializing model: ${e.toString()}';
      if (e.toString().contains('TimeoutException') || 
          e.toString().contains('timeout')) {
        errorMessage = 'Model loading timed out. The model file might be too large or corrupted. Please try selecting a different model or restarting the app.';
      } else if (e.toString().contains('Native FFI') || 
                 e.toString().contains('FFI')) {
        errorMessage = 'Native model loading failed. The model file might be corrupted or incompatible. Please try selecting a different model or restarting the app.';
      }
      
      // Always emit an error state to prevent black screen
      emit(ChatError(
        message: errorMessage,
        messages: const [],
      ));
    }
  }

  void _onSubscriptionError(
    SubscriptionErrorEvent event,
    Emitter<ChatState> emit,
  ) {
    emit(ChatError(message: event.error));
  }

  void _onHideInitialization(
    HideInitializationEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      emit((state as ChatLoaded).copyWith(isInitializing: false));
    }
  }

  Future<void> _onGetChatHistory(
    GetChatHistoryEvent event,
    Emitter<ChatState> emit,
  ) async {
    emit(ChatLoading());
    final result = await getChatHistory(NoParams());

    result.fold(
      (failure) =>
          emit(ChatError(message: failure.toString(), messages: const [])),
      (messages) =>
          emit(ChatLoaded(messages: messages, modelType: _currentModelType)),
    );
  }

  Future<void> _onSendMessage(
    SendMessageEvent event,
    Emitter<ChatState> emit,
  ) async {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;

      // Add user message immediately
      final userMessage = Message(
        content: event.message,
        role: MessageRole.user,
      );

      final updatedMessages = List<Message>.from(currentState.messages)
        ..add(userMessage);

      if (_currentModelType == ModelType.local) {
        // Use local model inference (now with TensorFlow Lite for stable iOS support)
        try {
          if (_modelPath == null || _modelPath!.isEmpty) {
            emit(
              ChatError(
                message: 'Please select a local model first. Tap the folder icon in the app bar to choose a model.',
                messages: currentState.messages,
              ),
            );
            return;
          }

          await updateChatHistory(userMessage);

          // Reset first token flag for new message
          _isFirstToken = true;

          // Show initialization loading indicator before sending
          // This will be hidden automatically when first token arrives
          emit(
            currentState
                .copyWith(
                  messages: updatedMessages,
                  isChatFinished: false,
                  isInitializing: true,
                )
                .clearCurrentResponse(),
          );

          // Send the whole chat, so the model remembers the conversation.
          // The model loads on the first message; the loading indicator is
          // hidden when the first token streams in.
          await modelService.sendMessages(updatedMessages);

          // The streaming responses will be handled by the subscription
        } catch (e) {
          emit(
            ChatError(
              message: 'Error processing message: ${e.toString()}',
              messages: currentState.messages,
            ),
          );
        }
      } else {
        // Use remote API (OpenAI, etc.)
        if (_currentModelAPIKey == null || _currentModelAPIKey!.isEmpty) {
          emit(
            ChatError(
              message: 'API key not initialized',
              messages: currentState.messages,
            ),
          );
          return;
        }
        if (_currentModelName == null || _currentModelName!.isEmpty) {
          emit(
            ChatError(
              message: 'Model name not initialized',
              messages: currentState.messages,
            ),
          );
          return;
        }

        emit(
          currentState
              .copyWith(messages: updatedMessages, isChatFinished: false)
              .clearCurrentResponse(),
        );

        final params = SendMessageParams(
          content: event.message,
          modelType: _currentModelType,
          modelName: _currentModelName!,
          apiKey: _currentModelAPIKey!,
        );
        print('Params - $params');

        final result = await sendMessage(params);

        result.fold(
          (failure) => emit(
            ChatError(
              message: failure.message,
              messages: currentState.messages,
            ),
          ),
          (assistantMessage) {
            if (state is ChatLoaded) {
              final latestState = state as ChatLoaded;
              final finalMessages = List<Message>.from(latestState.messages)
                ..add(assistantMessage);

              emit(
                latestState
                    .copyWith(messages: finalMessages, isChatFinished: true)
                    .clearCurrentResponse(),
              );
            }
          },
        );
      }
    }
  }

  void _onMessageStreaming(
    MessageStreamingEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      // Preserve isChatFinished: false during streaming
      emit(
        currentState
            .appendToCurrentResponse(event.token)
            .copyWith(isChatFinished: false),
      );
    }
  }

  Future<void> _onClearChat(
    ClearChatEvent event,
    Emitter<ChatState> emit,
  ) async {
    emit(ChatLoading());

    final result = await clearChatHistory(NoParams());

    result.fold(
      (failure) =>
          emit(ChatError(message: failure.toString(), messages: const [])),
      (_) => emit(ChatLoaded(messages: const [], modelType: _currentModelType)),
    );
  }

  void _onSwitchModelType(SwitchModelTypeEvent event, Emitter<ChatState> emit) {
    _currentModelType = event.modelType;
    _currentModelAPIKey = event.modelApiKey;
    _currentModelName = event.modelName;

    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      emit(currentState.copyWith(modelType: _currentModelType));
    } else {
      emit(ChatLoaded(messages: const [], modelType: _currentModelType));
    }
  }

  void _onCompleteResponse(
    CompleteResponseEvent event,
    Emitter<ChatState> emit,
  ) async {
    // If we have a current response in the state, add it as a complete message
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      final currentResponse = currentState.currentResponse;

      if (currentResponse != null && currentResponse.isNotEmpty) {
        // Create a new assistant message with the complete response
        final assistantMessage = Message(
          content: currentResponse,
          role: MessageRole.assistant,
        );

        // Add it to the message list
        final updatedMessages = List<Message>.from(currentState.messages)
          ..add(assistantMessage);

        // Update the chat history
        await updateChatHistory(assistantMessage);
        // Emit new state with the message added and current response cleared
        emit(
          currentState
              .copyWith(messages: updatedMessages, isChatFinished: true)
              .clearCurrentResponse(),
        );
      } else {
        // Even if response is empty, mark chat as finished
        emit(
          currentState.copyWith(isChatFinished: true).clearCurrentResponse(),
        );
      }
    }
  }

  @override
  Future<void> close() {
    _modelResponseSubscription?.cancel();
    modelService.dispose();
    return super.close();
  }
}
