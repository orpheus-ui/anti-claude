import SwiftUI

@main struct AntiClaudeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            GuardPanel(model: model)
        } label: {
            Image(systemName: model.canAccess ? "shield.checkered" : "shield.lefthalf.filled")
                .overlay(alignment: .topTrailing) {
                    if model.availableUpdate != nil {
                        Circle().fill(.orange).frame(width: 4, height: 4).offset(x: 2, y: -2)
                    }
                }
                .accessibilityLabel("Anti-Claude: \(model.headline)")
        }
        .menuBarExtraStyle(.window)
    }
}
