import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../data/services/app_icon_service.dart';
import '../../data/services/support_service.dart';
import 'legal_dialog.dart';

/// "Support Offline AI": optional tips and the Supporter subscription.
/// Hidden when the store has none of them, unless this is a Supporter
/// (who can still change the app icon offline).
class SupportCard extends StatelessWidget {
  final ColorScheme colorScheme;

  const SupportCard({super.key, required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    final support = sl<SupportService>();
    return ListenableBuilder(
      listenable: support,
      builder: (context, _) {
        if (support.tips.isEmpty &&
            support.plans.isEmpty &&
            !support.isSupporter) {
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
                if (AppIconService.isSupported) ...[
                  const SizedBox(height: 16),
                  _IconPicker(
                    isSupporter: support.isSupporter,
                    colorScheme: colorScheme,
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

/// The Supporter icons. Anyone can see them; Supporters can pick one.
class _IconPicker extends StatelessWidget {
  final bool isSupporter;
  final ColorScheme colorScheme;

  const _IconPicker({required this.isSupporter, required this.colorScheme});

  Future<void> _select(BuildContext context, String? key) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!isSupporter) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Become a Supporter to use this icon.')),
      );
      return;
    }
    final service = sl<AppIconService>();
    if (key == service.current) return;
    // Android closes the app when the launcher entry it was opened from is
    // switched off, so say so first.
    if (defaultTargetPlatform == TargetPlatform.android) {
      final change = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Change the app icon?'),
              content: const Text(
                'Offline AI will close to apply the new icon. '
                'You can open it again from your apps.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Change'),
                ),
              ],
            ),
      );
      if (change != true) return;
    }
    final ok = await service.select(key);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not change the app icon.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = sl<AppIconService>();
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              defaultTargetPlatform == TargetPlatform.macOS
                  ? 'Supporter Dock icons'
                  : 'Supporter app icons',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final MapEntry(:key, :value)
                    in AppIconService.icons.entries)
                  _IconChoice(
                    asset: 'assets/icon/alt/${key ?? 'classic'}.png',
                    name: value,
                    selected: service.current == key,
                    locked: !isSupporter && key != null,
                    colorScheme: colorScheme,
                    onTap: () => _select(context, key),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _IconChoice extends StatelessWidget {
  final String asset;
  final String name;
  final bool selected;
  final bool locked;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  const _IconChoice({
    required this.asset,
    required this.name,
    required this.selected,
    required this.locked,
    required this.colorScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: locked ? '$name icon, for Supporters' : '$name icon',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Column(
            children: [
              Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        width: 2,
                        color:
                            selected ? colorScheme.primary : Colors.transparent,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.asset(asset, width: 52, height: 52),
                    ),
                  ),
                  if (locked)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 10,
                        backgroundColor: colorScheme.surface,
                        child: Icon(
                          Icons.lock_rounded,
                          size: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                name,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
