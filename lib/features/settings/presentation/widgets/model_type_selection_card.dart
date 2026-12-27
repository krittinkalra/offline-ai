import 'dart:io';
import 'package:flutter/material.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/constants/model_type.dart';
import 'model_type_option.dart';

class ModelTypeSelectionCard extends StatelessWidget {
  final ColorScheme colorScheme;
  final ModelType selectedModelType;

  const ModelTypeSelectionCard({
    super.key,
    required this.colorScheme,
    required this.selectedModelType,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: colorScheme.surfaceVariant.withOpacity(0.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            _buildModelTypeOptions(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Icon(Icons.model_training_rounded, color: colorScheme.primary),
        const SizedBox(width: 12),
        Text(
          AppConstants.modelSelectionTitle,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildModelTypeOptions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModelTypeOption(
          title: AppConstants.localModelLabel,
          subtitle:
              Platform.isIOS
                  ? '🚀 iOS: Native llama.cpp framework'
                  : Platform.isMacOS
                  ? '🍎 macOS: Native llama.cpp framework'
                  : Platform.isWindows
                  ? '🪟 Windows: Native llama.cpp library'
                  : '🤖 Android: Native llama.cpp library',
          icon: Icons.computer_rounded,
          value: ModelType.local,
          groupValue: selectedModelType,
          colorScheme: colorScheme,
        ),
        const SizedBox(height: 16),
        _buildCloudProvidersGroup(context),
      ],
    );
  }

  Widget _buildCloudProvidersGroup(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.cloud_outlined,
                  size: 18,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cloud Models',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Use your own API key. Messages go straight to the provider you pick.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ModelTypeOption(
            title: AppConstants.openAiModelLabel,
            subtitle: 'Use OpenAI\'s API for chat completions',
            icon: Icons.cloud_outlined,
            logoUrl:
                'https://www.google.com/s2/favicons?domain=openai.com&sz=64',
            value: ModelType.openAi,
            groupValue: selectedModelType,
            colorScheme: colorScheme,
          ),
          const SizedBox(height: 4),
          ModelTypeOption(
            title: AppConstants.claudeModelLabel,
            subtitle: 'Use Anthropic\'s Claude API',
            icon: Icons.psychology_alt_outlined,
            logoUrl:
                'https://www.google.com/s2/favicons?domain=anthropic.com&sz=64',
            value: ModelType.claude,
            groupValue: selectedModelType,
            colorScheme: colorScheme,
          ),
          const SizedBox(height: 4),
          ModelTypeOption(
            title: AppConstants.openRouterModelLabel,
            subtitle: 'Use OpenRouter to access many models with one API key',
            icon: Icons.route_rounded,
            logoUrl:
                'https://www.google.com/s2/favicons?domain=openrouter.ai&sz=64',
            value: ModelType.openRouter,
            groupValue: selectedModelType,
            colorScheme: colorScheme,
          ),
          const SizedBox(height: 4),
          ModelTypeOption(
            title: AppConstants.ai4ChatModelLabel,
            subtitle: 'Use AI4Chat API for cloud inference',
            icon: Icons.chat_outlined,
            logoUrl:
                'https://www.google.com/s2/favicons?domain=ai4chat.co&sz=64',
            value: ModelType.ai4Chat,
            groupValue: selectedModelType,
            colorScheme: colorScheme,
          ),
        ],
      ),
    );
  }
}
