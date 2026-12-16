import CoreGraphics
import Foundation

struct Request {
  let time: Date
  let window: CGWindowID
  let offset: CGPoint
  let thread: UInt64
  let server: Int
  func isCurrent(now: Date, down: Date, pressed: Bool) -> Bool {
    pressed && (-0.005...0.40).contains(now.timeIntervalSince(time))
      && (-0.001...0.5).contains(time.timeIntervalSince(down))
  }
}

// The log and AppKit can arrive in either order. Only pair a rejection with
// the current press. Never carry a pending rejection across a release.
struct PressTracker {
  private(set) var down: Date?
  private var pending: Request?

  mutating func begin(at time: Date) -> Request? {
    down = time
    defer { pending = nil }
    return pending
  }

  mutating func reject(_ request: Request) -> Request? {
    guard down != nil else {
      pending = request
      return nil
    }
    return request
  }

  mutating func reset() {
    down = nil
    pending = nil
  }
}

// No guesses based on mouse travel alone. A request followed by an explicit
// rejection on the same WindowServer thread is the only positive signal.
struct Detector {
  static let predicate = """
    process == "WindowServer" AND (eventMessage CONTAINS "PackagesDragWindowRelativeToMouse" OR eventMessage CONTAINS "window drag trait" OR eventMessage CONTAINS "output event: beginDrag" OR eventMessage CONTAINS "input event: cancelDrag")
    """
  private struct Entry: Decodable {
    let timestamp: String
    let eventMessage: String
    let threadID: UInt64
    let processID: Int
  }
  private static let formatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZZZ"
    return f
  }()
  private static let pattern = try! NSRegularExpression(
    pattern: #"requesting window ([a-fA-F0-9]+) drag at offset (-?[0-9.]+), (-?[0-9.]+)"#)
  private var pending: Request?
  private var last: Request?
  private(set) var requests = 0
  private(set) var rejections = 0
  private(set) var matches = 0
  enum Signal {
    case skip
    case rejected(Request)
    case stop
  }
  mutating func read(_ data: Data) -> Signal {
    guard let entry = try? JSONDecoder().decode(Entry.self, from: data),
      let date = Self.formatter.date(from: entry.timestamp)
    else { return .skip }
    let msg = entry.eventMessage
    if msg.contains("PackagesDragWindowRelativeToMouse") {
      pending = nil
      let ns = msg as NSString
      guard
        let m = Self.pattern.firstMatch(in: msg, range: NSRange(location: 0, length: ns.length)),
        let num = UInt32(ns.substring(with: m.range(at: 1)), radix: 16), num > 0,
        let x = Double(ns.substring(with: m.range(at: 2))), x.isFinite,
        let y = Double(ns.substring(with: m.range(at: 3))), y.isFinite
      else { return .skip }
      requests += 1
      pending = Request(
        time: date, window: num, offset: CGPoint(x: x, y: y),
        thread: entry.threadID, server: entry.processID)
      return .skip
    }
    if msg.contains("beginDrag") || msg.contains("cancelDrag")
      || msg.contains("excluded, cancelling drag")
    {
      pending = nil
      return .stop
    }
    guard msg == "no client initiated window drag trait gesture to activate for mouse" else {
      return .skip
    }
    rejections += 1
    defer { pending = nil }
    guard let r = pending, r.thread == entry.threadID, r.server == entry.processID,
      (0...0.020).contains(date.timeIntervalSince(r.time))
    else { return .skip }
    if let prior = last, prior.window == r.window, prior.offset == r.offset,
      abs(r.time.timeIntervalSince(prior.time)) < 0.05
    {
      return .skip
    }
    last = r
    matches += 1
    return .rejected(r)
  }
}

struct Motion {
  let frame: CGRect
  let offset: CGPoint
  private(set) var target: CGPoint?
  private(set) var previous: CGPoint?
  init?(frame: CGRect, offset: CGPoint) {
    guard frame.width > 30, frame.height > 15,
      CGRect(origin: .zero, size: frame.size).contains(offset)
    else { return nil }
    self.frame = frame
    self.offset = offset
  }
  enum Step: Equatable {
    case wait, stop
    case move(CGPoint)
  }
  mutating func step(bounds: CGRect, pointer: CGPoint, samePress: Bool) -> Step {
    guard samePress, bounds.size == frame.size else { return .stop }
    let expected = target ?? frame.origin
    func close(_ p: CGPoint) -> Bool { hypot(bounds.minX - p.x, bounds.minY - p.y) <= 1.5 }
    guard close(expected) || previous.map(close) == true else { return .stop }
    let next = CGPoint(x: (pointer.x - offset.x).rounded(), y: (pointer.y - offset.y).rounded())
    if target == nil && hypot(next.x - frame.minX, next.y - frame.minY) < 5 { return .wait }
    guard target != next else { return .wait }
    previous = expected
    target = next
    return .move(next)
  }
}
