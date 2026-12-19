import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps for a while without waiting for animations to end (the chat shows
/// endless progress indicators while a model loads).
Future<void> pumpFor(WidgetTester t, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<void> settle(WidgetTester t) => pumpFor(t, const Duration(seconds: 3));

/// Pumps until [ready] is true, or fails after [timeout].
Future<void> waitFor(
  WidgetTester t,
  bool Function() ready,
  String what, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (!ready()) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $what');
    await t.pump(const Duration(milliseconds: 200));
  }
}

Future<void> openMultipleDevices(WidgetTester t) async {
  await t.tap(find.byTooltip('Settings'));
  await settle(t);
  final tile = find.text('Multiple devices');
  await t.scrollUntilVisible(
    tile,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await t.tap(tile);
  await settle(t);
}
