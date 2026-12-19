import 'package:flutter/material.dart';

Future<void> showLegalDialog(
  BuildContext context, {
  required bool isPrivacyPolicy,
}) {
  return showDialog(
    context: context,
    builder: (ctx) => _LegalDialog(isPrivacyPolicy: isPrivacyPolicy),
  );
}

class _LegalDialog extends StatelessWidget {
  final bool isPrivacyPolicy;

  const _LegalDialog({required this.isPrivacyPolicy});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final title = isPrivacyPolicy ? 'Privacy Policy' : 'Terms of Service';

    final body = isPrivacyPolicy ? _privacyPolicyText : _termsOfServiceText;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              body,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Contact: privacy@writecream.com',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

const _privacyPolicyText =
    'This app ("Offline AI") is committed to protecting your privacy.\n\n'
    'Data we collect:\n'
    '• No personal data is collected or transmitted to our servers.\n'
    '• All chat conversations are stored locally on your device only.\n'
    '• Local AI models run entirely on-device — your messages never leave your phone.\n\n'
    'Cloud providers:\n'
    'When you use a cloud provider (OpenAI, Claude, OpenRouter, AI4Chat) with your own API key, your messages are sent directly to that provider under their own privacy policy. We do not store or log these requests.\n\n'
    'Tips and Supporter subscription:\n'
    'Tips and the Supporter subscription are optional and handled by the device app store (App Store or Play Store), under that store\'s privacy policy. We do not receive your payment details.\n\n'
    'For full details, visit our Privacy Policy at writecream.com/privacy-policy or contact privacy@writecream.com.';

const _termsOfServiceText =
    'By using Offline AI, you agree to the following terms:\n\n'
    '1. Offline AI is free. Tips are optional, one-off payments that unlock no features. The optional Supporter subscription (monthly or yearly) adds a Supporter badge and alternative app icons; it renews automatically until you cancel it in your App Store or Google Play account settings, at least 24 hours before the end of the current period. Payment is charged to your store account. Refunds are handled by the store where you paid under that store\'s refund policy.\n\n'
    '2. Cloud provider usage (OpenAI, Claude, etc.) requires you to supply your own valid API key and is subject to each provider\'s own terms and pricing.\n\n'
    '3. The app is provided "as is" without warranty of any kind. We are not liable for any issues arising from third-party AI provider outages or changes.\n\n'
    '4. We reserve the right to update these terms at any time. Continued use of the app constitutes acceptance of updated terms.\n\n'
    'Questions? Contact us at privacy@writecream.com.';
