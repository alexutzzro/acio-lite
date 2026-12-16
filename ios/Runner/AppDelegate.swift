import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ACIO.LiquidGlass") else {
      return
    }

    let messenger = registrar.messenger()
    let enabled: Bool
    if #available(iOS 26.0, *), ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27 {
      registrar.register(LiquidGlassButtonFactory(messenger: messenger), withId: LiquidGlassButtonFactory.viewType)
      enabled = true
    } else {
      enabled = false
    }

    FlutterMethodChannel(name: "acio_lite/liquid_glass", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "isAvailable" {
          result(enabled)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
  }
}
