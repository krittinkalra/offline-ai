enum ModelType { local, openAi, ai4Chat, claude, openRouter }

extension ModelTypeX on ModelType {
  bool get isCloud => this != ModelType.local;

  String get displayName {
    switch (this) {
      case ModelType.local:
        return 'Local Model';
      case ModelType.openAi:
        return 'OpenAI';
      case ModelType.ai4Chat:
        return 'AI4Chat';
      case ModelType.claude:
        return 'Claude AI';
      case ModelType.openRouter:
        return 'OpenRouter';
    }
  }
}
