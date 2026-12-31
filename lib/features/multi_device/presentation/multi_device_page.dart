import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/di/injection_container.dart';
import '../data/helper_session.dart';
import '../data/pairing.dart';
import '../data/share_service.dart';

/// Settings → Multiple devices: pair with helper devices, or share this one.
class MultiDevicePage extends StatefulWidget {
  const MultiDevicePage({super.key});

  @override
  State<MultiDevicePage> createState() => _MultiDevicePageState();
}

class _MultiDevicePageState extends State<MultiDevicePage> {
  final _session = sl<HelperSession>();
  final _share = sl<ShareService>();
  String? _myAddress;

  /// Discovery never finishes, so the spinner stops after a while.
  bool _searching = true;
  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();
    _session.startDiscovery();
    _findMyAddress();
    _searchTimer = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => _searching = false);
    });
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _session.stopDiscovery();
    super.dispose();
  }

  /// A helper's name as seen on the network, which a helper added by address
  /// may only get once it has been found.
  String _label(HelperDevice helper) =>
      _session.found.where((d) => d.host == helper.host).firstOrNull?.name ??
      helper.name;

  /// A readable name for a helper typed in by address: its name if this
  /// device can see it on the network, else its host name, else [host].
  Future<String> _nameFor(String host) async {
    final seen = _session.found.where((d) => d.host == host).firstOrNull;
    if (seen != null) return seen.name;
    final ip = InternetAddress.tryParse(host);
    if (ip == null) return host.replaceAll(RegExp(r'\.local$'), '');
    try {
      final named = await ip.reverse().timeout(const Duration(seconds: 2));
      if (named.host != host) return named.host.split('.').first;
    } catch (_) {}
    return host;
  }

  Future<void> _findMyAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      final address =
          interfaces
              .expand((i) => i.addresses)
              .where((a) => !a.isLoopback && !a.isLinkLocal)
              .firstOrNull;
      if (mounted) setState(() => _myAddress = address?.address);
    } catch (_) {}
  }

  Future<void> _pair(HelperDevice helper) async {
    final result = await showDialog<_PairInput>(
      context: context,
      builder: (_) => _PairDialog(title: 'Pair with ${helper.name}'),
    );
    final code = result?.code;
    if (code == null || !mounted) return;
    try {
      await _session.add(helper, code);
      _snack('Paired with ${helper.name}. Your next message uses it.');
    } on PairingException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('Could not reach ${helper.name}: $e');
    }
  }

  Future<void> _addByAddress() async {
    final result = await showDialog<_PairInput>(
      context: context,
      builder:
          (_) => const _PairDialog(title: 'Add a device', askAddress: true),
    );
    final text = result?.address ?? '';
    final pairingCode = result?.code ?? '';
    if (text.isEmpty || !mounted) return;
    final [host, ...rest] = text.split(':');
    final helper = HelperDevice(
      name: await _nameFor(host),
      host: host,
      port: int.tryParse(rest.firstOrNull ?? '') ?? Pairing.port,
    );
    if (!mounted) return;
    try {
      await _session.add(helper, pairingCode);
      _snack('Paired with ${helper.name}. Your next message uses it.');
    } on PairingException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('Could not reach $host: $e');
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Multiple devices')),
      body: ListenableBuilder(
        listenable: Listenable.merge([_session, _session.split, _share]),
        builder:
            (context, _) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.chatMaxWidth,
                ),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(
                      'Run models that are too big for one device by splitting '
                      'them across your phones, tablets and computers on the '
                      'same Wi-Fi. Each device holds part of the model.',
                      style: text.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('Use other devices', style: text.titleMedium),
                    const SizedBox(height: 8),
                    if (_session.split.value.length > 1) ...[
                      _SplitBar(split: _session.split.value),
                      const SizedBox(height: 8),
                    ],
                    for (final link in _session.links)
                      ListTile(
                        leading: const Icon(Icons.link_rounded),
                        title: Text(_label(link.helper)),
                        subtitle: Text('Paired · ${link.helper.address}'),
                        trailing: IconButton(
                          tooltip: 'Stop using',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => _session.remove(link),
                        ),
                      ),
                    for (final d in _session.found)
                      if (!_session.isUsing(d))
                        ListTile(
                          leading: const Icon(Icons.devices_other_rounded),
                          title: Text(d.name),
                          subtitle: Text(
                            d.ramMb == null
                                ? d.host
                                : '${(d.ramMb! / 1024).toStringAsFixed(0)} GB · '
                                    '${d.host}',
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () => _pair(d),
                            child: const Text('Pair'),
                          ),
                        ),
                    if (_session.found
                        .where((d) => !_session.isUsing(d))
                        .isEmpty)
                      ListTile(
                        leading:
                            _searching
                                ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.wifi_find_rounded),
                        title: Text(
                          _searching
                              ? 'Looking for devices…'
                              : _session.links.isEmpty
                              ? 'No devices found yet'
                              : 'No other devices found yet',
                        ),
                        subtitle: Text(
                          'On the other device, open Offline AI → Settings → '
                          'Multiple devices and turn on Share this device.'
                          '${_searching ? '' : ' If it still doesn\'t show up, '
                                  'use Add by address.'}',
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _addByAddress,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add by address'),
                      ),
                    ),
                    const Divider(height: 32),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Share this device', style: text.titleMedium),
                      subtitle: Text(
                        _share.starting
                            ? 'Starting…'
                            : 'Let another device use this one\'s memory and '
                                'processor.',
                      ),
                      value: _share.isSharing || _share.starting,
                      onChanged:
                          _share.starting
                              ? null
                              : (on) => on ? _share.start() : _share.stop(),
                    ),
                    if (_share.error != null)
                      Text(_share.error!, style: TextStyle(color: cs.error)),
                    if (_share.isSharing) ...[
                      const SizedBox(height: 8),
                      Card(
                        elevation: 0,
                        color: cs.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Text('Pairing code', style: text.labelLarge),
                              const SizedBox(height: 4),
                              SelectableText(
                                _share.code ?? '',
                                style: text.displaySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 6,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${ShareService.deviceName}'
                                '${_myAddress == null ? '' : ' · $_myAddress'}'
                                '${_share.port == Pairing.port ? '' : ':${_share.port}'}',
                                style: text.bodyMedium,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _share.connectedTo == null
                                    ? 'Waiting for a device to pair…'
                                    : 'In use by ${_share.connectedTo}',
                                style: text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Keep Offline AI open on this screen while sharing. The '
                        'code changes each time you turn sharing on.',
                        style: text.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ),
    );
  }
}

typedef _PairInput = ({String address, String code});

/// Asks for a pairing code, and with [askAddress] the helper's address too.
/// Owns its text fields, so they outlive the dialog's closing animation.
class _PairDialog extends StatefulWidget {
  const _PairDialog({required this.title, this.askAddress = false});

  final String title;
  final bool askAddress;

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  final _address = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop<_PairInput>(context, (
    address: _address.text.trim(),
    code: _code.text.trim(),
  ));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.askAddress)
            TextField(
              controller: _address,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: '192.168.1.20',
              ),
            ),
          TextField(
            controller: _code,
            autofocus: !widget.askAddress,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Pairing code',
              helperText: 'Shown on the other device',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Pair')),
      ],
    );
  }
}

/// How the loaded model is split, as a bar with a legend.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.split});

  final List<({String name, double share})> split;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final colors = [cs.primary, cs.tertiary, cs.secondary, cs.error];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Row(
            children: [
              for (final (i, d) in split.indexed)
                Expanded(
                  flex: (d.share * 1000).round().clamp(1, 1000),
                  child: Container(
                    height: 12,
                    color: colors[i % colors.length],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          children: [
            for (final (i, d) in split.indexed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: colors[i % colors.length],
                  ),
                  const SizedBox(width: 4),
                  Text('${d.name} ${(d.share * 100).round()}%'),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Shown in the chat's app bar while the model runs on several devices.
class DeviceSplitChip extends StatelessWidget {
  const DeviceSplitChip({super.key});

  @override
  Widget build(BuildContext context) {
    final split = sl<HelperSession>().split;
    return ValueListenableBuilder(
      valueListenable: split,
      builder: (context, devices, _) {
        if (devices.length < 2) return const SizedBox.shrink();
        // Just the count on phones, so the chat title keeps its room.
        final narrow = MediaQuery.sizeOf(context).width < 500;
        return Padding(
          padding: const EdgeInsets.only(right: 4),
          child: ActionChip(
            avatar: const Icon(Icons.devices_rounded, size: 16),
            label: Text(
              narrow ? '${devices.length}' : '${devices.length} devices',
            ),
            tooltip: 'Running on ${devices.length} devices',
            visualDensity: VisualDensity.compact,
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const MultiDevicePage(),
                  ),
                ),
          ),
        );
      },
    );
  }
}
