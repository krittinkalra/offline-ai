import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppIcon") {
      AppIconChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Supporter icons: "midnight" uses the AppIcon-Midnight icon set; nil is the standard icon.
enum AppIconChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "offline_ai/app_icon", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let app = UIApplication.shared
      switch call.method {
      case "get":
        result(app.alternateIconName.map { $0.replacingOccurrences(of: "AppIcon-", with: "").lowercased() })
      case "set":
        guard app.supportsAlternateIcons else { return result(false) }
        let name = (call.arguments as? String).map { "AppIcon-" + $0.prefix(1).uppercased() + $0.dropFirst() }
        app.setAlternateIconName(name) { error in
          DispatchQueue.main.async { result(error == nil) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
