import Flutter
import UIKit

@available(iOS 26.0, *)
final class LiquidGlassButtonFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "acio_lite/liquid_glass_button"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let options = args as? [String: Any] ?? [:]
    let channel = FlutterMethodChannel(
      name: "\(Self.viewType)/\(viewId)",
      binaryMessenger: messenger
    )
    return LiquidGlassButtonView(frame: frame, options: options, channel: channel)
  }
}

@available(iOS 26.0, *)
private final class LiquidGlassButtonView: NSObject, FlutterPlatformView {
  private let button: UIButton
  private let channel: FlutterMethodChannel

  init(frame: CGRect, options: [String: Any], channel: FlutterMethodChannel) {
    let label = options["label"] as? String
    let iconOnly = options["iconOnly"] as? Bool ?? false
    let prominent = options["prominent"] as? Bool ?? false

    var configuration: UIButton.Configuration = prominent ? .prominentGlass() : .glass()
    configuration.title = iconOnly ? nil : label
    configuration.image = (options["symbol"] as? String).flatMap { UIImage(systemName: $0) }
    configuration.imagePadding = 8
    if iconOnly {
      configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
    }
    if prominent {
      configuration.baseBackgroundColor = UIColor(red: 0.23, green: 0.89, blue: 0.86, alpha: 1)
      configuration.baseForegroundColor = UIColor(red: 0.03, green: 0.15, blue: 0.14, alpha: 1)
    }

    let nativeButton = UIButton(configuration: configuration, primaryAction: UIAction { _ in
      channel.invokeMethod("pressed", arguments: nil)
    })
    nativeButton.frame = frame
    nativeButton.overrideUserInterfaceStyle = .dark
    nativeButton.accessibilityLabel = label
    nativeButton.isEnabled = options["enabled"] as? Bool ?? true
    button = nativeButton
    self.channel = channel
    super.init()

    channel.setMethodCallHandler { [weak nativeButton] call, result in
      guard call.method == "setEnabled", let enabled = call.arguments as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      nativeButton?.isEnabled = enabled
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { button }
}
