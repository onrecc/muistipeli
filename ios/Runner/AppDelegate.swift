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

    // Tells Dart which way the interface is rotated. iOS reports equal
    // landscape safe-area insets on both sides, so this is how the home
    // screen knows which side the Dynamic Island is on.
    let orientationChannel = FlutterMethodChannel(
      name: "muistipeli/orientation",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    orientationChannel.setMethodCallHandler { call, result in
      guard call.method == "interfaceOrientation" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Self.interfaceOrientationName())
    }
  }

  private static func interfaceOrientationName() -> String {
    guard
      let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first
    else { return "unknown" }

    let orientation: UIInterfaceOrientation
    if #available(iOS 16.0, *) {
      orientation = scene.effectiveGeometry.interfaceOrientation
    } else {
      orientation = scene.interfaceOrientation
    }

    switch orientation {
    case .landscapeLeft: return "landscapeLeft"
    case .landscapeRight: return "landscapeRight"
    case .portrait: return "portrait"
    case .portraitUpsideDown: return "portraitUpsideDown"
    default: return "unknown"
    }
  }
}
