import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:llm_cpp_chat_app/features/model_picker/presentation/bloc/model_picker_bloc.dart';
import 'package:llm_cpp_chat_app/features/model_picker/presentation/bloc/model_picker_state.dart';
import 'package:llm_cpp_chat_app/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:llm_cpp_chat_app/features/settings/presentation/bloc/settings_state.dart';
import '../../../../core/constants/model_type.dart';
import '../../../model_picker/presentation/pages/model_picker_page.dart';
import '../../../settings/presentation/pages/settings_page.dart';
import '../../domain/entities/message.dart';
import '../bloc/chat_bloc.dart';
import '../bloc/chat_event.dart';
import '../bloc/chat_state.dart';
import '../widgets/app_bar_title.dart';
import '../widgets/chat_app_bar_actions.dart';
import '../widgets/chat_list_view.dart';
import '../widgets/error_message_display.dart';
import '../widgets/message_input_area.dart';
import '../widgets/model_loading_indicator.dart';
import '../../../multi_device/presentation/multi_device_page.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  // bool _isActive = true; // State managed by MessageInputArea now

  @override
  void initState() {
    super.initState();
    // Check current state before loading chat history
    // If model initialization is already in progress (ChatLoading),
    // don't call GetChatHistoryEvent() as InitializeModelEvent will handle it
    final currentState = context.read<ChatBloc>().state;
    if (currentState is ChatInitial) {
      // Only load chat history if we're in initial state
      // If ChatLoading, model initialization is in progress and will load history when done
      context.read<ChatBloc>().add(GetChatHistoryEvent());
    }
    // Ensure model path is initialized if ModelPickerBloc already loaded it
    // (BlocListener only fires on state changes, so we miss the initial emission)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final modelPickerState = context.read<ModelPickerBloc>().state;
      if (modelPickerState is ModelPickerLoaded &&
          modelPickerState.modelPath != null &&
          modelPickerState.modelPath!.isNotEmpty) {
        context.read<ChatBloc>().add(
          InitializeModelEvent(modelPath: modelPickerState.modelPath!),
        );
      }
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendMessage() {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;

    context.read<ChatBloc>().add(SendMessageEvent(message: message));
    // setState(() {
    //   _isActive = false; // No longer needed here
    // });
    _messageController.clear();
    _focusNode.unfocus(); // Unfocus after sending

    // Scroll to the bottom after the message is sent
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom();
    });
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SettingsPage()),
    );
  }

  void _changeLocalModel() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ModelPickerPage()),
    );
  }

  void _selectLocalModel() {
    _changeLocalModel(); // Navigate to picker
  }

  void _clearChat() {
    context.read<ChatBloc>().add(ClearChatEvent());
  }

  void _dismissError() {
    context.read<ChatBloc>().add(
      GetChatHistoryEvent(),
    ); // Or appropriate event to clear error
  }

  @override
  Widget build(BuildContext context) {
    // Get theme safely with fallback
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return MultiBlocListener(
      listeners: [
        BlocListener<ModelPickerBloc, ModelPickerState>(
          listener: (context, state) {
            try {
              if (state is ModelPickerLoaded && state.modelPath != null) {
                // Update the model path in the chat bloc
                context.read<ChatBloc>().add(
                  InitializeModelEvent(modelPath: state.modelPath!),
                );
              }
              if (state is ModelPickerError) {
                // Handle error state
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: ${state.message}'),
                    backgroundColor: colorScheme.error,
                  ),
                );
              }
            } catch (e, stackTrace) {
              debugPrint('Error in ModelPickerBloc listener: $e');
              debugPrint('Stack trace: $stackTrace');
            }
          },
        ),

        BlocListener<SettingsBloc, SettingsState>(
          listener: (context, state) {
            try {
              if (state is SettingsLoaded) {
                // Update settings in the chat bloc if needed
                context.read<ChatBloc>().add(
                  SwitchModelTypeEvent(
                    modelType: state.modelType,
                    modelApiKey: state.getApiKey(state.modelType),
                    modelName: state.getModelName(state.modelType),
                  ),
                );
              }
              if (state is SettingsError) {
                // Handle error state
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: ${state.message}'),
                    backgroundColor: colorScheme.error,
                  ),
                );
              }
            } catch (e, stackTrace) {
              debugPrint('Error in SettingsBloc listener: $e');
              debugPrint('Stack trace: $stackTrace');
            }
          },
        ),
      ],
      child: Builder(
        builder: (context) {
          try {
            return BlocBuilder<ChatBloc, ChatState>(
              builder: (context, state) {
                // Initialize all variables with safe defaults
                bool isReady = false;
                bool isLoading = false;
                ModelType modelType = ModelType.local;
                List<Message> messages = [];
                String currentResponse = '';
                String errorMessage = '';
                bool isChatFinished = true;

                // Explicit state handling - ensure all states are covered
                if (state is ChatLoaded) {
                  isReady = true;
                  isLoading = false;
                  modelType = state.modelType;
                  messages = state.messages;
                  currentResponse = state.currentResponse ?? '';
                  isChatFinished = state.isChatFinished ?? true;

                  // Auto-scroll when new content is added
                  if (currentResponse.isNotEmpty || messages.isNotEmpty) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _scrollToBottom(),
                    );
                  }
                } else if (state is ChatError) {
                  // Keep previous messages if available from a prior ChatLoaded state
                  isReady = true;
                  isLoading = false;
                  messages = state.messages ?? [];
                  errorMessage = state.message;
                  isChatFinished = true;
                } else if (state is ChatLoading) {
                  // Keep isReady false during loading to show loading indicator
                  isReady = false;
                  isLoading = true;
                  isChatFinished = true;
                } else if (state is ChatInitial) {
                  // Explicit handling for ChatInitial state
                  isReady = false;
                  isLoading = true;
                  isChatFinished = true;
                  // All other variables already have safe defaults
                }

                // Build UI with defensive null checks
                return Scaffold(
                  appBar: AppBar(
                    scrolledUnderElevation: 1,
                    elevation: 0,
                    shadowColor: colorScheme.shadow.withOpacity(0.1),
                    surfaceTintColor: Colors.transparent,
                    centerTitle: false,
                    title: AppBarTitle(
                      modelType: modelType,
                      isReady: isReady,
                      colorScheme: colorScheme,
                      theme: theme,
                    ),
                    actions: [
                      if (modelType == ModelType.local)
                        const DeviceSplitChip(),
                      ChatAppBarActions(
                        modelType: modelType,
                        colorScheme: colorScheme,
                        onSelectLocalModel: _selectLocalModel,
                        onChangeLocalModel: _changeLocalModel,
                        onOpenSettings: _openSettings,
                        onClearChat: _clearChat,
                      ),
                    ],
                  ),
                  body: SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        // Error message display
                        if (errorMessage.isNotEmpty)
                          ErrorMessageDisplay(
                            errorMessage: errorMessage,
                            colorScheme: colorScheme,
                            onDismiss: _dismissError,
                            actionLabel: errorMessage.contains('select a local model')
                                ? 'Select Model'
                                : null,
                            onAction: errorMessage.contains('select a local model')
                                ? _changeLocalModel
                                : null,
                          ),

                        // Model initialization loading indicator
                        if (state is ChatLoaded && state.isInitializing)
                          ModelLoadingIndicator(
                            message: 'Preparing model...',
                            colorScheme: colorScheme,
                          ),

                        // Show loading indicator when model is being initialized (ChatLoading state)
                        if (state is ChatLoading)
                          ModelLoadingIndicator(
                            message: 'Loading model...',
                            colorScheme: colorScheme,
                          ),

                        // Show loading indicator for ChatInitial state
                        if (state is ChatInitial)
                          ModelLoadingIndicator(
                            message: 'Initializing...',
                            colorScheme: colorScheme,
                          ),

                        // Chat messages area
                        Expanded(
                          child: ChatListView(
                            isReady: isReady,
                            messages: messages,
                            currentResponse: currentResponse,
                            scrollController: _scrollController,
                            colorScheme: colorScheme,
                            isChatFinished: isChatFinished,
                          ),
                        ),

                        // Message input area
                        MessageInputArea(
                          messageController: _messageController,
                          focusNode: _focusNode,
                          isLoading:
                              isLoading ||
                              (state is ChatLoaded && state.isInitializing),
                          isChatFinished: isChatFinished,
                          isActive:
                              !isLoading &&
                              !(state is ChatLoaded && state.isInitializing),
                          onSendMessage: _sendMessage,
                          colorScheme: colorScheme,
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          } catch (e, stackTrace) {
            // Error boundary - return error widget instead of crashing
            debugPrint('Error building ChatPage: $e');
            debugPrint('Stack trace: $stackTrace');

            return Scaffold(
              appBar: AppBar(title: const Text('Error')),
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 64,
                          color: colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'An error occurred',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Please restart the app. If the problem persists, try selecting a different model.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () {
                            // Try to reload chat history
                            context.read<ChatBloc>().add(GetChatHistoryEvent());
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
        },
      ),
    );
  }
}
