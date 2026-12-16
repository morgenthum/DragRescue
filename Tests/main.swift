import CoreGraphics
import Foundation

var checks = 0
func check(_ value: Bool, _ line: Int = #line) {
  guard value else { fatalError("Check failed at line \(line)") }
  checks += 1
}
func entry(_ msg: String, _ fraction: String = "601212", thread: Int = 123, server: Int = 567)
  -> Data
{
  try! JSONSerialization.data(withJSONObject: [
    "eventMessage": msg, "timestamp": "2026-01-01 10:00:00.\(fraction)+0100",
    "threadID": thread, "processID": server,
  ])
}
let req = entry(
  "abc[PackagesDragWindowRelativeToMouse]: connection abc requesting window 2a drag at offset 250.25, 18.75"
)
let rejection = "no client initiated window drag trait gesture to activate for mouse"
let fail = entry(rejection, "601231")
let cancel = entry("client initiated window drag trait excluded, cancelling drag")
func count(_ rows: [Data]) -> Int {
  var d = Detector()
  for r in rows { _ = d.read(r) }
  return d.matches
}
check(count([fail]) == 0)
check(count([req, fail, req, fail]) == 1)
check(count([req, entry(rejection, "700000")]) == 0)
check(count([req, entry(rejection, thread: 445)]) == 0)
check(count([req, entry(rejection, server: 501)]) == 0)
check(count([req, cancel, fail]) == 0)
check(count([req, entry("[2a] output event: beginDrag"), fail]) == 0)
check(count([req, entry("input event: cancelDrag"), fail]) == 0)
check(count([Data([1, 2]), req, entry("PackagesDragWindowRelativeToMouse bad"), fail]) == 0)
var d = Detector()
_ = d.read(req)
guard case .rejected(let r) = d.read(fail) else { fatalError() }
check(r.window == 0x2a && r.offset == CGPoint(x: 250.25, y: 18.75))
let now = r.time.addingTimeInterval(0.08)
let down = r.time.addingTimeInterval(-0.004)
check(r.isCurrent(now: now, down: down, pressed: true))
check(!r.isCurrent(now: now, down: now, pressed: true))
check(!r.isCurrent(now: now, down: down, pressed: false))
check(!r.isCurrent(now: r.time.addingTimeInterval(1), down: down, pressed: true))
check(!r.isCurrent(now: now, down: r.time.addingTimeInterval(-0.589), pressed: true))
var press = PressTracker()
check(press.begin(at: down) == nil)
check(press.reject(r)?.window == r.window)
press.reset()
check(press.reject(r) == nil)
check(press.begin(at: down)?.isCurrent(now: now, down: press.down!, pressed: true) == true)
check(press.begin(at: now) == nil)
check(!r.isCurrent(now: now, down: press.down!, pressed: true))
press.reset()
check(press.reject(r) == nil)
press.reset()
check(press.begin(at: now) == nil)
let b = CGRect(x: -500, y: 110, width: 850, height: 500)
let offset = CGPoint(x: 200, y: 15)
let mouse = CGPoint(x: -260, y: 149)
check(Motion(frame: b, offset: CGPoint(x: 1000, y: 0)) == nil)
var motion = Motion(frame: b, offset: offset)!
check(motion.step(bounds: b, pointer: CGPoint(x: -298, y: 126), samePress: true) == .wait)
check(motion.step(bounds: b.offsetBy(dx: 4, dy: 3), pointer: mouse, samePress: true) == .stop)
check(motion.step(bounds: b.insetBy(dx: 1, dy: 1), pointer: mouse, samePress: true) == .stop)
check(motion.step(bounds: b, pointer: mouse, samePress: true) == .move(CGPoint(x: -460, y: 134)))
check(motion.step(bounds: b.offsetBy(dx: 40, dy: 24), pointer: mouse, samePress: true) == .wait)
check(motion.step(bounds: b.offsetBy(dx: 40, dy: 24), pointer: mouse, samePress: false) == .stop)

// Exercise the startup and permission flows without registering a login item,
// touching the user's permissions or starting the menu bar app.
var state = RecoveryState.observing
var authorized = false
var canMonitor = true
var starts = 0
var stops = 0
var accessChecks = 0
func refresh(_ wanted: Bool) {
  state.refresh(wanted: wanted, trusted: {
    accessChecks += 1
    return authorized
  }, enable: {
    starts += 1
    return canMonitor
  }, disable: { stops += 1 })
}
refresh(false)
check(state == .observing && starts == 0 && accessChecks == 0)
refresh(true)
check(state == .waitingForAccess && starts == 0)
refresh(false)
authorized = true
refresh(false)
check(state == .observing && starts == 0)
refresh(true)
check(state == .active && starts == 1)
refresh(true)
check(state == .active && starts == 1 && stops == 0)
authorized = false
refresh(true)
check(state == .waitingForAccess && stops == 1)
authorized = true
canMonitor = false
refresh(true)
check(state == .monitorFailed && state.toggleKey == "retry")
canMonitor = true
refresh(true)
check(state == .active && starts == 3)
refresh(false)
check(state == .observing && stops == 2)
refresh(true)
state.disconnect { stops += 1 }
check(state == .disconnected && stops == 3)
refresh(true)
check(state == .disconnected && starts == 4)

for locale in ["de", "en"] {
  let path = "Resources/\(locale).lproj/Localizable.strings"
  let data = try Data(contentsOf: URL(fileURLWithPath: path))
  let table = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
  for mode: RecoveryState in [.observing, .waitingForAccess, .active, .monitorFailed, .disconnected] {
    check(table[mode.titleKey]?.isEmpty == false)
    check(table[mode.toggleKey]?.isEmpty == false)
  }
  for outcome in Rescue.Outcome.allCases {
    check(table[outcome.rawValue]?.isEmpty == false)
  }
}
print("\(checks) checks passed")
