import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    AppIconChannel.register(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Supporter icons. macOS apps can't change their Finder icon without breaking
/// their signature, so the chosen icon is the Dock icon while the app runs.
enum AppIconChannel {
  private static let key = "AppIconName"

  static func register(messenger: FlutterBinaryMessenger) {
    apply(UserDefaults.standard.string(forKey: key))
    let channel = FlutterMethodChannel(name: "offline_ai/app_icon", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "get":
        result(UserDefaults.standard.string(forKey: key))
      case "set":
        let name = call.arguments as? String
        UserDefaults.standard.set(name, forKey: key)
        apply(name)
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func apply(_ name: String?) {
    NSApp.applicationIconImage = name.flatMap {
      NSImage(named: "AppIcon" + $0.prefix(1).uppercased() + $0.dropFirst())
    }
  }
}
