import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';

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

/// Saves the app's current frame to Documents/shots/<name>.png. (Works on a
/// locked Mac, where a screen capture would be black.)
Future<void> shot(WidgetTester t, String name, {double pixelRatio = 2}) async {
  await t.pump();
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await t.runAsync(() async {
    final image = await layer.toImage(view.paintBounds, pixelRatio: pixelRatio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/shots/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('SHOT:${file.path}');
  });
}
