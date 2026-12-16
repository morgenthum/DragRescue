import AppKit
import ApplicationServices
import SwiftUI

if CommandLine.arguments.contains("--replay") {
  var detector = Detector()
  while let line = readLine() {
    if case .rejected(let r) = detector.read(Data(line.utf8)) {
      print("Matched window", String(r.window, radix: 16))
    }
  }
  print(
    "Requests", detector.requests, "Rejections", detector.rejections, "Matches",
    detector.matches)
  exit(0)
}
if CommandLine.arguments.contains("--predicate") {
  print(Detector.predicate)
  exit(0)
}

final class LogReader {
  private let process = Process()
  private let pipe = Pipe()
  private var lines = Data()
  private var detector = Detector()
  var ready: () -> Void = {}
  var report: (Detector.Signal, Int) -> Void = { _, _ in }
  var ended: () -> Void = {}
  func launch() throws {
    process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    process.arguments = [
      "stream", "--style", "ndjson", "--level", "info", "--predicate", Detector.predicate,
    ]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    process.terminationHandler = { [weak self] _ in
      DispatchQueue.main.async { self?.ended() }
    }
    try process.run()
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.consume() }
  }
  func stop() { if process.isRunning { process.terminate() } }
  private func consume() {
    var first = true
    while true {
      let block = pipe.fileHandleForReading.availableData
      if block.isEmpty { break }
      if first {
        first = false
        DispatchQueue.main.async { [weak self] in self?.ready() }
      }
      lines.append(block)
      while let end = lines.firstIndex(of: 10) {
        let signal = detector.read(lines[lines.startIndex..<end])
        lines.removeSubrange(...end)
        if case .skip = signal { continue }
        let count = detector.matches
        DispatchQueue.main.async { [weak self] in self?.report(signal, count) }
      }
      if lines.count > 262144 { lines.removeAll() }
    }
  }
}

if CommandLine.arguments.contains("--probe") {
  let stream = LogReader()
  var received = false
  stream.ready = { received = true }
  stream.ended = {
    print("Log stream unavailable")
    exit(1)
  }
  try stream.launch()
  DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    stream.stop()
    print(received ? "Log stream produced output" : "No output received")
    exit(received ? 0 : 1)
  }
  dispatchMain()
}

final class MenuApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private var item: NSStatusItem!
  private let menu = NSMenu()
  private let mode = NSMenuItem()
  private let stats = NSMenuItem()
  private let toggle = NSMenuItem()
  private let grant = NSMenuItem()
  private let result = NSMenuItem()
  private lazy var settings: NSWindow = {
    let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
    window.title = NSLocalizedString("settingsTitle", comment: "")
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.center()
    return window
  }()
  private let reader = LogReader()
  private let rescue = Rescue()
  private var state = RecoveryState.observing
  private var accessCheck: Timer?
  private var matches = 0
  private var moves = 0
  func applicationDidFinishLaunching(_ notification: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.menu = menu
    menu.delegate = self
    menu.autoenablesItems = false
    mode.isEnabled = false
    stats.isEnabled = false
    menu.addItem(mode)
    menu.addItem(stats)
    result.isEnabled = false
    result.isHidden = true
    menu.addItem(result)
    menu.addItem(.separator())
    grant.title = NSLocalizedString("accessSettings", comment: "")
    grant.target = self
    grant.action = #selector(openAccessSettings)
    menu.addItem(grant)
    toggle.target = self
    toggle.action = #selector(change)
    menu.addItem(toggle)
    menu.addItem(.separator())
    menu.addItem(withTitle: NSLocalizedString("settings", comment: ""),
      action: #selector(openSettings), keyEquivalent: ",").target = self
    menu.addItem(withTitle: NSLocalizedString("about", comment: ""),
      action: #selector(openAbout), keyEquivalent: "").target = self
    menu.addItem(.separator())
    let quit = menu.addItem(
      withTitle: NSLocalizedString("quit", comment: ""),
      action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    quit.target = NSApp
    rescue.onResult = { [weak self] outcome in
      guard let self else { return }
      if outcome == .moved { self.moves += 1 }
      self.result.title = NSLocalizedString(outcome.rawValue, comment: "")
      self.result.isHidden = false
      self.updateCounts()
    }
    reader.report = { [weak self] signal, total in
      guard let self else { return }
      self.matches = total
      switch signal {
      case .rejected(let request):
        self.refreshAccess()
        self.result.isHidden = true
        if self.state == .active { self.rescue.start(request) }
      case .stop: self.rescue.stop()
      case .skip: break
      }
      self.updateCounts()
    }
    reader.ended = { [weak self] in self?.disconnect() }
    do { try reader.launch() } catch { disconnect() }
    setRecovery(UserDefaults.standard.bool(forKey: SettingsView.recoveryKey))
  }

  @objc private func openAbout() { showAboutPanel() }
  @objc private func openSettings() {
    NSApp.activate()
    settings.makeKeyAndOrderFront(nil)
  }
  func menuWillOpen(_ menu: NSMenu) { refreshAccess() }

  func applicationWillTerminate(_ notification: Notification) {
    accessCheck?.invalidate()
    rescue.disable()
    reader.stop()
  }

  private func disconnect() {
    state.disconnect(disable: rescue.disable)
    update()
  }

  private func refreshAccess() {
    if state == .active || state == .waitingForAccess { setRecovery(true) }
  }

  private func setRecovery(_ wanted: Bool) {
    let previous = state
    state.refresh(wanted: wanted, trusted: AXIsProcessTrusted, enable: rescue.enable,
                  disable: rescue.disable)
    if previous != state || mode.title.isEmpty { update() }
  }

  private func updateCounts() {
    stats.title = String(
      format: NSLocalizedString("counts", comment: "Matched requests and attempted recoveries"),
      matches, moves)
  }

  private func update() {
    if state == .waitingForAccess {
      if accessCheck == nil {
        accessCheck = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
          guard AXIsProcessTrusted() else { return }
          self?.refreshAccess()
        }
        accessCheck?.tolerance = 0.5
      }
    } else {
      accessCheck?.invalidate()
      accessCheck = nil
    }
    let icon: String
    switch state {
    case .active: icon = "macwindow.and.cursorarrow"
    case .observing: icon = "macwindow"
    case .waitingForAccess: icon = "lock.trianglebadge.exclamationmark"
    case .monitorFailed, .disconnected: icon = "exclamationmark.triangle"
    }
    mode.title = NSLocalizedString(state.titleKey, comment: "")
    updateCounts()
    item.button?.image =
      NSImage(systemSymbolName: icon, accessibilityDescription: "DragRescue")
      ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: "DragRescue")
    item.button?.toolTip = "DragRescue – " + mode.title
    grant.isHidden = state != .waitingForAccess
    toggle.title = NSLocalizedString(state.toggleKey, comment: "")
    toggle.isEnabled = state != .disconnected
  }

  @objc private func change() {
    if state == .active || state == .waitingForAccess {
      setRecovery(false)
    } else if AXIsProcessTrusted() {
      setRecovery(true)
    } else {
      requestAccess()
    }
  }

  @objc private func openAccessSettings() {
    let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    if !NSWorkspace.shared.open(url) { requestAccess() }
  }

  private func requestAccess() {
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = NSLocalizedString("alert", comment: "")
    alert.informativeText = NSLocalizedString("explanation", comment: "")
    alert.addButton(withTitle: NSLocalizedString("request", comment: ""))
    alert.addButton(withTitle: NSLocalizedString("cancel", comment: ""))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    _ = AXIsProcessTrustedWithOptions(
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    setRecovery(true)
  }
}
let app = NSApplication.shared
let delegate = MenuApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
