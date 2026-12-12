import AppKit
#if SWIFT_PACKAGE
import GuardCore
#endif

@MainActor enum DesktopLauncher {
    static let claudeBundleIdentifier = "com.anthropic.claudefordesktop"

    enum LaunchError: LocalizedError {
        case notInstalled, alreadyRunning, launchFailed

        var errorDescription: String? {
            switch self {
            case .notInstalled: return "Claude Desktop is not installed."
            case .alreadyRunning: return "Quit Claude Desktop, then open it here to apply the timezone."
            case .launchFailed: return "macOS could not open Claude Desktop."
            }
        }
    }

    static func launch(timeZone: DesktopTimeZone) async throws {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: claudeBundleIdentifier) else {
            throw LaunchError.notInstalled
        }
        try await launch(applicationURL: url, timeZone: timeZone)
    }

    // Separate URL entry point permits integration checks with an owned test app.
    static func launch(applicationURL: URL, timeZone: DesktopTimeZone) async throws {
        guard let bundleIdentifier = Bundle(url: applicationURL)?.bundleIdentifier else {
            throw LaunchError.launchFailed
        }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty else {
            throw LaunchError.alreadyRunning
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.environment = timeZone.launchEnvironment
        configuration.createsNewApplicationInstance = false
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration) { application, error in
                if let error { continuation.resume(throwing: error) }
                else if application != nil { continuation.resume() }
                else { continuation.resume(throwing: LaunchError.launchFailed) }
            }
        }
    }
}
