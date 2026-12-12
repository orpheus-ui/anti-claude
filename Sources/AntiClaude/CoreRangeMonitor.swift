import Foundation
import Combine
#if SWIFT_PACKAGE
import GuardCore
#endif

/// Tracks published data only. A fetched page never directly changes root firewall rules.
@MainActor final class CoreRangeMonitor: ObservableObject {
    @Published private(set) var snapshot = ClaudeIPRanges.bundled
    @Published private(set) var status = "Bundled core IP data"
    @Published private(set) var checking = false
    @Published private(set) var automatic: Bool
    private let defaults: UserDefaults
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var tunnel: TunnelInterface?
    private var generation = UUID()
    private var lastAttempt = Date.distantPast
    private static let cacheKey = "publishedClaudeCoreIPRanges.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        automatic = defaults.object(forKey: "automaticClaudeIPRangeChecks") as? Bool ?? true
        if let data = defaults.data(forKey: Self.cacheKey), data.count <= 32 * 1024,
           let cached = try? JSONDecoder().decode(ClaudeIPRanges.self, from: data),
           let date = cached.checkedAt, date <= Date().addingTimeInterval(300),
           let retained = try? cached.retainingPreviousBlocks(.bundled) {
            snapshot = retained
            status = "Cached core IP data"
        }
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    func setAutomatic(_ enabled: Bool) {
        automatic = enabled
        defaults.set(enabled, forKey: "automaticClaudeIPRangeChecks")
        if enabled { checkIfDue() }
        else { cancel() }
    }

    func vpnChanged(_ snapshot: VPNDetectionSnapshot) {
        if let tunnel, !snapshot.trustedTunnels.contains(tunnel) { cancel() }
        checkIfDue()
    }

    func checkIfDue(now: Date = Date()) {
        guard automatic, now.timeIntervalSince(lastAttempt) >= 30 * 60,
              now.timeIntervalSince(snapshot.checkedAt ?? .distantPast) >= 24 * 60 * 60 else { return }
        check()
    }

    func check() {
        guard !checking else { return }
        guard let selected = VPNDetector.capture().trustedTunnels.first else {
            status = "IP check waiting for VPN"
            return
        }
        generation = UUID()
        let requestGeneration = generation
        tunnel = selected
        checking = true
        lastAttempt = Date()
        status = "Checking official IP source…"
        task = Task {
            defer {
                if generation == requestGeneration {
                    checking = false
                    tunnel = nil
                    task = nil
                }
            }
            do {
                let data = try await VPNBoundHTTPS.fetch(.claudeIPRanges, tunnel: selected)
                let candidate = try ClaudeIPRanges.parseOfficialMarkdown(data)
                guard generation == requestGeneration else { return }
                let changed = candidate.networks != snapshot.networks
                // Preserve bundled/earlier blocks in the cached safety set. Removals
                // require a future, explicit enforcement review.
                let retained = try candidate.retainingPreviousBlocks(snapshot)
                let cache = try JSONEncoder().encode(retained)
                defaults.set(cache, forKey: Self.cacheKey)
                snapshot = retained
                status = changed ? "IP data changed; review needed" : "Official IP source checked"
            } catch {
                guard generation == requestGeneration else { return }
                status = "IP check failed; kept previous data"
            }
        }
    }

    private func cancel() {
        generation = UUID()
        task?.cancel()
        task = nil
        tunnel = nil
        checking = false
        status = "IP check paused; kept previous data"
    }
}
