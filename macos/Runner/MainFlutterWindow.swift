import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var native: NativeChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.minSize = NSSize(width: 980, height: 640)
    self.setContentSize(NSSize(width: 1200, height: 780))
    self.center()
    self.title = "Spaceboard"
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.backgroundColor = NSColor(red: 0x13 / 255, green: 0x14 / 255, blue: 0x17 / 255, alpha: 1)
    self.delegate = self
    self.setFrameAutosaveName("SpaceboardMain")

    RegisterGeneratedPlugins(registry: flutterViewController)
    native = NativeChannel(messenger: flutterViewController.engine.binaryMessenger, window: self)

    super.awakeFromNib()
  }

  /// With the menu bar item showing, closing the window only hides it, like the SwiftUI app.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if native?.hasStatusItem == true {
      orderOut(nil)
      return false
    }
    return true
  }

  func show() {
    makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}

/// The `spaceboard/native` channel: the few things Dart can't do well on its own on macOS.
final class NativeChannel: NSObject {
  private let channel: FlutterMethodChannel
  private weak var window: MainFlutterWindow?
  private var statusItem: NSStatusItem?
  private var menuState: [String: Any] = [:]

  var hasStatusItem: Bool { statusItem != nil }

  init(messenger: FlutterBinaryMessenger, window: MainFlutterWindow) {
    channel = FlutterMethodChannel(name: "spaceboard/native", binaryMessenger: messenger)
    self.window = window
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "trash":
      guard let path = args["path"] as? String else { return result(nil) }
      do {
        var out: NSURL?
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &out)
        result(out?.path)
      } catch {
        result(FlutterError(code: "trash", message: error.localizedDescription, details: nil))
      }

    case "disk":
      let home = FileManager.default.homeDirectoryForCurrentUser
      let v = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
      let free = v?.volumeAvailableCapacityForImportantUsage ?? Int64(v?.volumeAvailableCapacity ?? 0)
      result(["total": Int64(v?.volumeTotalCapacity ?? 0), "free": free])

    case "runningApps":
      let ids = Set(args["ids"] as? [String] ?? [])
      var names: [String] = []
      for app in NSWorkspace.shared.runningApplications {
        guard let id = app.bundleIdentifier, ids.contains(id), let name = app.localizedName, !names.contains(name) else { continue }
        names.append(name)
      }
      result(names)

    case "pickFolders":
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.allowsMultipleSelection = true
      panel.prompt = "Add"
      panel.message = args["message"] as? String ?? ""
      if let window {
        panel.beginSheetModal(for: window) { response in
          result(response == .OK ? panel.urls.map(\.path) : [])
        }
      } else {
        result(panel.runModal() == .OK ? panel.urls.map(\.path) : [])
      }

    case "reveal":
      let urls = (args["paths"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
        .filter { FileManager.default.fileExists(atPath: $0.path) }
      if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
      result(nil)

    case "open":
      if let s = args["url"] as? String, let url = s.hasPrefix("/") ? URL(fileURLWithPath: s) : URL(string: s) {
        NSWorkspace.shared.open(url)
      }
      result(nil)

    case "menuBar":
      menuState = args
      updateStatusItem()
      result(nil)

    case "showWindow":
      window?.show()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Menu bar

  private func updateStatusItem() {
    let visible = menuState["visible"] as? Bool ?? false
    guard visible else {
      if let s = statusItem { NSStatusBar.system.removeStatusItem(s) }
      statusItem = nil
      return
    }
    if statusItem == nil {
      statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }
    guard let item = statusItem, let button = item.button else { return }
    button.image = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: "Spaceboard")
    button.imagePosition = .imageLeading
    button.title = (menuState["showFree"] as? Bool ?? true) ? " " + (menuState["free"] as? String ?? "") : ""

    let menu = NSMenu()
    func info(_ text: String, bold: Bool = false) {
      let m = NSMenuItem(title: text, action: nil, keyEquivalent: "")
      m.isEnabled = false
      if bold {
        m.attributedTitle = NSAttributedString(string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
      }
      menu.addItem(m)
    }
    func action(_ title: String, _ id: String, key: String = "") {
      let m = NSMenuItem(title: title, action: #selector(menuAction(_:)), keyEquivalent: key)
      m.target = self
      m.representedObject = id
      menu.addItem(m)
    }
    info("\(menuState["free"] as? String ?? "") free", bold: true)
    info("of \(menuState["total"] as? String ?? "")")
    if let marked = menuState["marked"] as? String, !marked.isEmpty { info("Marked to clean: \(marked)") }
    menu.addItem(.separator())
    action("Open Spaceboard", "open")
    let scanning = menuState["scanning"] as? Bool ?? false
    action(scanning ? "Scanning…" : "Scan", "scan")
    if scanning { menu.items.last?.isEnabled = false }
    action("Settings…", "settings", key: ",")
    menu.addItem(.separator())
    let quit = NSMenuItem(title: "Quit Spaceboard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    menu.addItem(quit)
    item.menu = menu
  }

  @objc private func menuAction(_ sender: NSMenuItem) {
    guard let id = sender.representedObject as? String else { return }
    window?.show()
    channel.invokeMethod("menuAction", arguments: id)
  }
}
