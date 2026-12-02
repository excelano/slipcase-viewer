// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  let openedFiles = OpenedFiles()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OpenedFiles") {
      openedFiles.register(with: registrar.messenger())
    }
  }
}

final class OpenedFiles {
  private var pending: [[String: String]] = []
  private var channel: FlutterMethodChannel?
  private var dartReady = false
  private let inbox = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Inbox", isDirectory: true)

  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.excelano.slipcase.viewer/files", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, call.method == "take" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(self.pending)
      self.pending.removeAll()
      self.dartReady = true
    }
    self.channel = channel
  }

  func take(_ urls: [URL]) {
    let items = urls.compactMap(copy)
    guard !items.isEmpty else { return }
    if dartReady {
      channel?.invokeMethod("open", arguments: items)
    } else {
      pending += items
    }
  }

  private func copy(_ url: URL) -> [String: String]? {
    guard url.isFileURL else { return nil }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let dir = caches.appendingPathComponent("incoming/\(UUID().uuidString)", isDirectory: true)
    let target = dir.appendingPathComponent("received")
    var copied = false
    var coordination: NSError?
    NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordination) { readable in
      copied = (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil
        && (try? FileManager.default.copyItem(at: readable, to: target)) != nil
    }
    guard copied else {
      try? FileManager.default.removeItem(at: dir)
      return nil
    }
    if url.standardizedFileURL.path.hasPrefix(inbox.standardizedFileURL.path) {
      try? FileManager.default.removeItem(at: url)
    }
    return ["path": target.path, "name": url.lastPathComponent]
  }
}
