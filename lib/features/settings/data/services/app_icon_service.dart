import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Supporter icons. Native code on iOS, Android and macOS switches the
/// app icon (on macOS, the Dock icon while the app runs).
class AppIconService extends ChangeNotifier {
  static const _channel = MethodChannel('offline_ai/app_icon');

  /// Icon keys and names; null is the standard icon. Previews are in
  /// assets/icon/alt/<key>.png ("classic" for the standard one).
  static const icons = <String?, String>{
    null: 'Classic',
    'midnight': 'Midnight',
    'sunset': 'Sunset',
    'forest': 'Forest',
    'grape': 'Grape',
  };

  static bool get isSupported =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid || Platform.isMacOS);

  String? current;

  Future<void> load() async {
    if (!isSupported) return;
    try {
      current = await _channel.invokeMethod<String>('get');
      notifyListeners();
    } on PlatformException catch (e) {
      debugPrint('Could not read the app icon: $e');
    }
  }

  /// Returns false if the system refused the change.
  Future<bool> select(String? key) async {
    if (!isSupported || key == current) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('set', key) ?? false;
      if (ok) {
        current = key;
        notifyListeners();
      }
      return ok;
    } on PlatformException catch (e) {
      debugPrint('Could not change the app icon: $e');
      return false;
    }
  }
}
