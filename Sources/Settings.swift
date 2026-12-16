import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
  static let recoveryKey = "automaticRecoveryAtLaunch"
  @AppStorage(recoveryKey) private var recoverAtLaunch = false
  @State private var status = SMAppService.mainApp.status
  @State private var failure: String?

  var body: some View {
    Form {
      Section {
        Toggle("login", isOn: Binding(
          get: { status == .enabled || status == .requiresApproval },
          set: setLogin
        ))
        if status == .requiresApproval {
          Text("loginApproval").foregroundStyle(.secondary)
          Button("loginSettings") { SMAppService.openSystemSettingsLoginItems() }
        }
        Toggle("autoStart", isOn: $recoverAtLaunch)
      } footer: {
        Text("autoStartHint").fixedSize(horizontal: false, vertical: true)
      }
    }
    .formStyle(.grouped)
    .toggleStyle(.switch)
    .frame(width: 440, height: status == .requiresApproval ? 242 : 160)
    .onAppear { status = SMAppService.mainApp.status }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
      _ in status = SMAppService.mainApp.status
    }
    .alert("loginError", isPresented: Binding(
      get: { failure != nil }, set: { if !$0 { failure = nil } }
    )) {
      Button("OK") { failure = nil }
    } message: { Text(failure ?? "") }
  }

  private func setLogin(_ enabled: Bool) {
    let service = SMAppService.mainApp
    do {
      if enabled {
        try service.register()
      } else {
        try service.unregister()
      }
    } catch {
      failure = error.localizedDescription
    }
    status = service.status
  }
}

func showAboutPanel() {
  let style = NSMutableParagraphStyle()
  style.alignment = .center
  let text = NSMutableAttributedString(
    string: NSLocalizedString("summary", comment: "") + "\n\n",
    attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor,
                 .paragraphStyle: style])
  text.append(NSAttributedString(
    string: NSLocalizedString("project", comment: ""),
    attributes: [.link: "https://github.com/morgenthum/DragRescue", .paragraphStyle: style,
                 .font: NSFont.systemFont(ofSize: 12)]))
  NSApp.activate()
  NSApp.orderFrontStandardAboutPanel(options: [.credits: text])
}
