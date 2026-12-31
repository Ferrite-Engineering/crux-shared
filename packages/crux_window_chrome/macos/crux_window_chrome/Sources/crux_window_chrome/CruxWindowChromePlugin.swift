// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import Cocoa
import FlutterMacOS

/// The macOS side of crux_window_chrome: a directed cross-probe's foreground
/// hand-off.
///
/// `MethodChannelWindowForegroundHandoff` (lib/src/window_foreground.dart)
/// invokes it. The user clicked Cross-probe to one named app in this one, the
/// active app, so this app yields activation to the target; the target, when
/// the request arrives with the hand-off, activates and brings its window to
/// the front. Since macOS 14 an app comes forward only when the active app
/// yields to it, so without the yield the target could only bounce its Dock
/// icon. A broadcast never reaches this plugin: the shared CXP runtime hands
/// over only on a request sent to one peer.
///
/// It also answers the request-attention channel: an actionable inbound
/// cross-probe asks for the user's attention without taking focus, and the
/// Dock icon bounces. `MethodChannelWindowAttentionRequester`
/// (lib/src/window_attention.dart) invokes it.
///
/// Flutter's generated registrant registers it (`pluginClass` in the
/// package's pubspec), once per engine; no runner registers it by hand.
///
/// Channel name: `crux_window_chrome/attention`
/// Methods:
///   - `requestUserAttention({kind: "informational" | "critical"})` -> null
///     `informational` (and any other value) is
///     `NSApp.requestUserAttention(.informationalRequest)`, one bounce;
///     `critical` is `.criticalRequest`, bounces until the app is active.
///     It never raises or foregrounds a window.
///   - anything else -> `FlutterMethodNotImplemented`
///
/// Channel name: `crux_window_chrome/foreground`
/// Methods:
///   - `yieldForeground({pid: int})` -> `String?`
///     yields activation to the running application with that process
///     identifier (`NSApp.yieldActivation(to:)` on macOS 14 and later; earlier
///     releases need no yield) and answers `""`, or null when no such
///     application runs.
///   - `takeForeground({token: String})` -> `Bool`
///     activates the app and orders this engine's window front, then answers
///     true. If macOS declines the activation, the Dock icon bounces, so the
///     user is never left with nothing.
///   - anything else -> `FlutterMethodNotImplemented`
public class CruxWindowChromePlugin: NSObject, FlutterPlugin {
  /// Weak: the engine owns the registrar for its whole life.
  private weak var registrar: FlutterPluginRegistrar?

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = CruxWindowChromePlugin(registrar: registrar)
    let foreground = FlutterMethodChannel(
      name: "crux_window_chrome/foreground",
      binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(instance, channel: foreground)
    let attention = FlutterMethodChannel(
      name: "crux_window_chrome/attention",
      binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(instance, channel: attention)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "requestUserAttention":
      let args = call.arguments as? [String: Any]
      let kind = args?["kind"] as? String
      let requestType: NSApplication.RequestUserAttentionType =
        (kind == "critical") ? .criticalRequest : .informationalRequest
      NSApp.requestUserAttention(requestType)
      result(nil)
    case "yieldForeground":
      let args = call.arguments as? [String: Any]
      guard let pid = (args?["pid"] as? NSNumber)?.int32Value, pid > 0 else {
        result(nil)
        return
      }
      result(yieldForeground(to: pid_t(pid)))
    case "takeForeground":
      result(takeForeground())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The window this engine draws in, read at call time: a runner sets its
  /// content view controller before it registers the plugins, and a window
  /// may be replaced later. The main window when the view has none.
  private var window: NSWindow? {
    registrar?.view?.window ?? NSApp.mainWindow
  }

  private func yieldForeground(to pid: pid_t) -> String? {
    guard let target = NSRunningApplication(processIdentifier: pid) else {
      return nil
    }
    if #available(macOS 14.0, *) {
      NSApp.yieldActivation(to: target)
    }
    return ""
  }

  private func takeForeground() -> Bool {
    let window = self.window
    if let window = window, window.isMiniaturized {
      window.deminiaturize(nil)
    }
    if #available(macOS 14.0, *) {
      NSApp.activate()
    } else {
      NSApp.activate(ignoringOtherApps: true)
    }
    window?.makeKeyAndOrderFront(nil)
    // Activation on macOS 14 is cooperative and may be declined (the user
    // clicked elsewhere first). Then ask for attention instead.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      if !NSApp.isActive {
        NSApp.requestUserAttention(.informationalRequest)
      }
    }
    return true
  }
}
