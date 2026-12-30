class AppConstants {
  /// Widest the conversation gets, so lines stay readable in a large
  /// desktop window.
  static const double chatMaxWidth = 820;

  // App Info
  static const String appName = 'Offline AI : Private, Local GPT';
  static const String appVersion = '1.0.0';

  // Model Files
  static const List<String> supportedModelExtensions = ['gguf'];

  // Chat Messages
  static const String welcomeMessage =
      'Welcome to Offline AI : Private, Local GPT! You can chat with a local model or use OpenAI.';
  static const String modelLoadingMessage = 'Loading model, please wait...';
  static const String modelLoadingErrorMessage =
      'Failed to load model. Please try again with a different model file.';

  // UI Text
  static const String pickModelButtonText =
      'Select Model File from Local Storage';
  static const String chatScreenTitle = 'Chat with LLM';
  static const String messageHint = 'Type your message...';
  static const String sendButtonText = 'Send';
  static const String selectFromDownloadButtonText = 'Browse Other Models';

  //BASE URL of the API
  static const String openAiBaseUrl =
      'https://api.openai.com/v1/chat/completions';
  static const String ai4ChatBaseUrl =
      'https://app.ai4chat.co/api/v1/chat/completions';
  static const String claudeaiBaseUrl = 'https://api.anthropic.com/v1/messages';
  static const String openRouterBaseUrl =
      'https://openrouter.ai/api/v1/chat/completions';

  // Settings
  static const String settingsTitle = 'Settings';
  static const String openAiSettingsTitle = 'OpenAI Settings';
  static const String localModelSettingsTitle = 'Local Model Settings';
  static const String apiKeyHint = 'Enter your OpenAI API key';
  static const String saveButtonText = 'Save';
  static const String apiKeySavedMessage =
      'Model credentials saved successfully';
  static const String apiKeyErrorMessage = 'Please enter a valid API key';
  static const String modelNameErrorMessage =
      'Please enter a model name (e.g., gpt-4, claude-3-opus)';
  static const String cloudConfigRequiredMessage =
      'Please enter API key and model name for the selected provider before returning to chat.';

  // Model Selection
  static const String modelSelectionTitle = 'Select Model Type';
  static const String localModelLabel = 'Local Model';
  static const String openAiModelLabel = 'OpenAI';
  static const String claudeModelLabel = 'Claude AI';
  static const String ai4ChatModelLabel = 'AI4Chat';
  static const String openRouterModelLabel = 'OpenRouter';
  static const String customModelLabel = 'Custom API';
  static const String openAiApiKeyMissing =
      'Please set your OpenAI API key in settings first';
  static const String claudeApiKeyMissing =
      'Please set your Claude API key in settings first';
  static const String ai4ChatApiKeyMissing =
      'Please set your AI4Chat API key in settings first';
  static const String openRouterApiKeyMissing =
      'Please set your OpenRouter API key in settings first';

  // Model Settings
  static const String ai4ChatSettingsTitle = 'AI4Chat Settings';
  static const String claudeSettingsTitle = 'Claude AI Settings';
  static const String openRouterSettingsTitle = 'OpenRouter Settings';
  static const String customSettingsTitle = 'Custom API Settings';
  static const String modelNameLabel = 'Model Name';
  static const String modelNameHint = 'Enter model name';
  static const String apiKeyLabel = 'API Key';

  // Download Manager — models are saved to applicationDocumentsDirectory/models
}
