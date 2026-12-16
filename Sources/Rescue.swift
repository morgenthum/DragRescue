import AppKit
import ApplicationServices

private func attribute(_ window: AXUIElement, _ key: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(window, key as CFString, &value) == .success else {
    return nil
  }
  return value
}
private func rect(_ w: AXUIElement) -> CGRect? {
  guard let p = attribute(w, kAXPositionAttribute), let s = attribute(w, kAXSizeAttribute),
    CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID()
  else { return nil }
  var b = CGRect.zero
  guard AXValueGetValue(p as! AXValue, .cgPoint, &b.origin),
    AXValueGetValue(s as! AXValue, .cgSize, &b.size)
  else { return nil }
  return b
}
private func pressed() -> Bool { CGEventSource.buttonState(.combinedSessionState, button: .left) }
// The server's window number identifies a visible surface. Only use AX when
// the foreground process exposes exactly one matching, movable window.
private func resolve(_ id: CGWindowID) -> (AXUIElement, CGRect, pid_t)? {
  guard
    let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first,
    info[kCGWindowNumber as String] as? UInt32 == id,
    info[kCGWindowIsOnscreen as String] as? Bool == true,
    info[kCGWindowLayer as String] as? Int == 0,
    let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
    NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
    let bounds = info[kCGWindowBounds as String] as? NSDictionary,
    let b = CGRect(dictionaryRepresentation: bounds)
  else { return nil }
  let app = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(app, 0.08)
  guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] else { return nil }
  var matches: [AXUIElement] = []
  for w in windows {
    AXUIElementSetMessagingTimeout(w, 0.08)
    guard let a = rect(w), abs(a.minX - b.minX) < 1, abs(a.minY - b.minY) < 1,
      abs(a.width - b.width) < 1, abs(a.height - b.height) < 1
    else { continue }
    matches.append(w)
  }
  guard matches.count == 1, let w = matches.first,
    attribute(w, "AXFullScreen") as? Bool != true,
    attribute(w, kAXMinimizedAttribute) as? Bool != true
  else { return nil }
  var movable = DarwinBoolean(false)
  guard AXUIElementIsAttributeSettable(w, kAXPositionAttribute as CFString, &movable) == .success,
    movable.boolValue
  else { return nil }
  return (w, b, pid)
}
final class Rescue {
  private var timer: Timer?
  private var monitor: Any?
  private var press = PressTracker()
  enum Outcome: String, CaseIterable {
    case moved, released, expired, unavailable, interrupted, refused
  }
  var onResult: (Outcome) -> Void = { _ in }
  private var awaitingResult = false

  private func finish(_ outcome: Outcome) {
    guard awaitingResult else { return }
    awaitingResult = false
    onResult(outcome)
  }

  // CGEventSource's elapsed time and counters can lag by a whole click.
  // Use the event timestamp for timing and the live button state as a guard.
  func enable() -> Bool {
    if monitor != nil { return true }
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) {
      [weak self] event in
      guard let self else { return }
      if event.type == .leftMouseUp {
        self.stop(.released)
        return
      }
      if self.timer != nil { self.stop() }
      let age = ProcessInfo.processInfo.systemUptime - event.timestamp
      if let request = self.press.begin(at: Date().addingTimeInterval(-age)) {
        self.recover(request)
      }
    }
    return monitor != nil
  }

  func disable() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    stop()
  }

  func stop(_ outcome: Outcome = .interrupted) {
    timer?.invalidate()
    timer = nil
    press.reset()
    finish(outcome)
  }

  func start(_ request: Request) {
    guard monitor != nil, timer == nil else { return }
    awaitingResult = true
    guard pressed() else { stop(.released); return }
    if let ready = press.reject(request) { recover(ready) }
  }

  private func recover(_ request: Request) {
    guard let down = press.down,
      request.isCurrent(now: Date(), down: down, pressed: pressed())
    else { finish(.expired); return }
    guard AXIsProcessTrusted(), let (win, start, pid) = resolve(request.window),
      var motion = Motion(frame: start, offset: request.offset)
    else { finish(.unavailable); return }
    guard request.isCurrent(now: Date(), down: down, pressed: pressed()), press.down == down
    else { finish(.expired); return }
    let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
      guard let self else { return }
      guard pressed(), self.press.down == down,
        NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
        let pointer = CGEvent(source: nil)?.location, let b = rect(win),
        !CGEventSource.keyState(.combinedSessionState, key: 53)
      else {
        self.stop()
        return
      }
      switch motion.step(bounds: b, pointer: pointer, samePress: pressed() && self.press.down == down) {
      case .stop: self.stop()
      case .wait: break
      case .move(var p):
        guard pressed(), self.press.down == down,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { self.stop(); return }
        guard let value = AXValueCreate(.cgPoint, &p),
          AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, value) == .success
        else {
          self.stop(.refused)
          return
        }
        self.finish(.moved)
      }
    }
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }
}
