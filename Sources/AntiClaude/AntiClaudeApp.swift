import SwiftUI

@main struct AntiClaudeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            GuardPanel(model: model)
        } label: {
            Image(systemName: statusSymbol)
                .overlay(alignment: .topTrailing) {
                    if model.availableUpdate != nil {
                        Circle().fill(.orange).frame(width: 4, height: 4).offset(x: 2, y: -2)
                    }
                }
                .accessibilityLabel("Anti-Claude, firewall \(model.headline)")
        }
        .menuBarExtraStyle(.window)
    }

    private var statusSymbol: String {
        switch model.protectionState {
        case .ready: return "checkmark.shield"
        case .blocked: return "lock.shield"
        case .needsAttention: return "exclamationmark.shield"
        case .checking, .settingUp, .off: return "shield"
        }
    }
}
