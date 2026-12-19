import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../data/services/support_service.dart';
import 'legal_dialog.dart';

/// "Support Offline AI": optional tips and the Supporter subscription.
/// Hidden when the store has none of them.
class SupportCard extends StatelessWidget {
  final ColorScheme colorScheme;

  const SupportCard({super.key, required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    final support = sl<SupportService>();
    return ListenableBuilder(
      listenable: support,
      builder: (context, _) {
        if (support.tips.isEmpty && support.plans.isEmpty) {
          return const SizedBox.shrink();
        }
        final small = TextStyle(
          fontSize: 13,
          height: 1.4,
          color: colorScheme.onSurfaceVariant,
        );
        final store = Platform.isAndroid ? 'Google Play' : 'App Store';
        return Card(
          elevation: 0,
          color: colorScheme.surfaceVariant.withOpacity(0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.favorite_rounded, color: colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Support Offline AI',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (support.isSupporter)
                      Chip(
                        avatar: const Icon(Icons.verified_rounded, size: 16),
                        label: const Text('Supporter'),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: colorScheme.primaryContainer,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  support.isSupporter
                      ? 'Thank you for being a Supporter! You keep Offline AI '
                          'free and open source for everyone.'
                      : 'Offline AI is free and open source. If it helps you, '
                          'a tip or becoming a Supporter keeps it going. '
                          'Everything in the app stays free either way.',
                  style: small,
                ),
                if (support.tips.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'One-time tip',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in support.tips)
                        FilledButton.tonal(
                          onPressed:
                              support.isPending ? null : () => support.tip(t),
                          child: Text(t.price),
                        ),
                    ],
                  ),
                ],
                if (support.plans.isNotEmpty && !support.isSupporter) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Become a Supporter',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Get a Supporter badge and alternative app icons.',
                    style: small,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in support.plans)
                        FilledButton(
                          onPressed:
                              support.isPending
                                  ? null
                                  : () => support.subscribe(p),
                          child: Text(
                            '${p.price} / '
                            '${SupportService.isMonthly(p) ? 'month' : 'year'}',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Renews automatically until cancelled. Cancel any time '
                    'in your $store account settings.',
                    style: small.copyWith(fontSize: 12),
                  ),
                ],
                if (support.message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    support.message!,
                    style: TextStyle(fontSize: 13, color: colorScheme.primary),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: support.isPending ? null : support.restore,
                      child: const Text('Restore purchases'),
                    ),
                    TextButton(
                      onPressed:
                          () =>
                              showLegalDialog(context, isPrivacyPolicy: false),
                      child: const Text('Terms of Use'),
                    ),
                    TextButton(
                      onPressed:
                          () => showLegalDialog(context, isPrivacyPolicy: true),
                      child: const Text('Privacy Policy'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
