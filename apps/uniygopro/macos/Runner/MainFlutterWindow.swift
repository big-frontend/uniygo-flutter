import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var previousFullScreen: Bool?
  private var pendingFullScreen: Bool?
  private var transitioning = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    self.zoom(nil)
    configureRidingWindow(flutterViewController.engine.binaryMessenger)
  }

  private func configureRidingWindow(_ messenger: FlutterBinaryMessenger) {
    let center = NotificationCenter.default
    for name in [NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification] {
      center.addObserver(self, selector: #selector(startTransition), name: name, object: self)
    }
    for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
      center.addObserver(self, selector: #selector(finishTransition), name: name, object: self)
    }
    let channel = FlutterMethodChannel(name: "uniygo/riding-window", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "setActive":
        if call.arguments as? Bool == true {
          if self.previousFullScreen == nil {
            self.previousFullScreen = self.pendingFullScreen ?? self.styleMask.contains(.fullScreen)
          }
          self.pendingFullScreen = true
        } else {
          self.pendingFullScreen = self.previousFullScreen
          self.previousFullScreen = nil
        }
        self.applyWindowMode()
        result(nil)
      case "isFullScreen":
        result(self.transitioning ? nil : self.styleMask.contains(.fullScreen))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  @objc private func startTransition(_ note: Notification) {
    transitioning = true
  }

  @objc private func finishTransition(_ note: Notification) {
    transitioning = false
    // A quick exit can arrive before AppKit finishes entering full screen.
    DispatchQueue.main.async { [weak self] in self?.applyWindowMode() }
  }

  private func applyWindowMode() {
    guard !transitioning, let target = pendingFullScreen else { return }
    pendingFullScreen = nil
    if styleMask.contains(.fullScreen) != target {
      toggleFullScreen(nil)
    }
  }
}
