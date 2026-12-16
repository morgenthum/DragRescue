// Session intent is separate from the preference for future launches.
// Only the explicit menu action may ask macOS to show a permission prompt.
enum RecoveryState: Equatable {
  case observing, waitingForAccess, active, monitorFailed, disconnected

  mutating func refresh(wanted: Bool, trusted: () -> Bool, enable: () -> Bool, disable: () -> Void) {
    guard self != .disconnected else { return }
    if !wanted {
      if self == .active { disable() }
      self = .observing
    } else if !trusted() {
      if self == .active { disable() }
      self = .waitingForAccess
    } else if self != .active {
      self = enable() ? .active : .monitorFailed
    }
  }

  mutating func disconnect(disable: () -> Void) {
    disable()
    self = .disconnected
  }

  var titleKey: String {
    switch self {
    case .observing: return "observing"
    case .waitingForAccess: return "waiting"
    case .active: return "enabled"
    case .monitorFailed: return "monitorFailed"
    case .disconnected: return "stopped"
    }
  }

  var toggleKey: String {
    switch self {
    case .active, .waitingForAccess: return "disable"
    case .monitorFailed: return "retry"
    case .observing, .disconnected: return "enable"
    }
  }
}
