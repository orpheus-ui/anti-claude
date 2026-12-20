import AppKit
import Combine
import Darwin
import NetworkExtension
import ServiceManagement
import SystemExtensions
#if canImport(Sparkle)
import Sparkle
#endif
#if SWIFT_PACKAGE
import GuardCore
#endif

@MainActor final class AppModel: NSObject, ObservableObject, OSSystemExtensionRequestDelegate {
    let coreRanges = CoreRangeMonitor()
    private var coreRangeObserver: AnyCancellable?
    @Published private(set) var detectedVPN = VPNDetectionSnapshot()
    @Published private(set) var isBusy = false
    @Published private(set) var isEnabled = false
    @Published private(set) var health: ProviderHealth?
    private var currentTime = Date()
    @Published var message: String?
    @Published var startsAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var availableUpdate: ReleaseNotice?
    @Published private(set) var checkingUpdates = false
    @Published private(set) var updateMessage = "Updates from GitHub"
    @Published private(set) var automaticUpdates = UserDefaults.standard.object(forKey: "automaticUpdateChecks") as? Bool ?? true
    @Published private(set) var desktopTimeZone = (UserDefaults.standard.string(forKey: "claudeDesktopTimeZone")
        .flatMap(DesktopTimeZone.init(identifier:))) ?? .system
    @Published private(set) var isLaunchingClaude = false
    @Published private(set) var claudeIsRunning = !NSRunningApplication
        .runningApplications(withBundleIdentifier: DesktopLauncher.claudeBundleIdentifier).isEmpty
    @Published private(set) var matchesVPNTimeZone = UserDefaults.standard.bool(forKey: "matchVPNTimeZone")
        && UserDefaults.standard.bool(forKey: "vpnTimeZoneLookupConsent")
    @Published private(set) var matchingVPNTimeZone = false
    @Published private(set) var matchedVPNTimeZone: DesktopTimeZone?
    @Published private(set) var timeZoneMessage: String?
    @Published private(set) var packetFirewallState = ProtectionState.off
    @Published private(set) var packetFirewallError: String?
    @Published private(set) var packetFirewallBusy = false
    @Published private(set) var firewallLoginAccount = PacketFirewallLogin.configuredUserID()
    @Published private(set) var firewallLoginBusy = false
    @Published private(set) var firewallLoginError: String?
    private var vpnTimeZoneTask: Task<Void, Never>?
    private var vpnTimeZoneGeneration = UUID()

    let usesPacketFilter: Bool
    private var applied = GuardConfiguration()
    private var lastHealth = Date.distantPast
    private var firstHealthCheck = Date.distantPast
    private var timer: Timer?
    private var vpnMonitor: VPNMonitor?
    private var xpc: NSXPCConnection?
    private var connectionGeneration = UUID()
    private var pendingHealthRequest: UUID?
    private var requestStarted = Date.distantPast
    private var updateTimer: Timer?
    #if canImport(Sparkle)
    private var updaterController: SPUStandardUpdaterController?
    private var updaterObserver: AnyCancellable?
    #endif
    @Published private(set) var canCheckForUpdates = true
    var supportsInAppUpdates: Bool {
        #if canImport(Sparkle)
        return updaterController != nil
        #else
        return false
        #endif
    }
    let releaseVersion = ReleaseVersion(Bundle.main.object(forInfoDictionaryKey: "GuardReleaseVersion") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.4")!
    var installedVersionLabel: String {
        let version = "Version \(releaseVersion.display)"
        guard let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              !build.isEmpty else { return version }
        return "\(version) (build \(build))"
    }

    var protectionState: ProtectionState {
        protectionState(at: currentTime)
    }

    private func protectionState(at time: Date) -> ProtectionState {
        if usesPacketFilter {
            return packetFirewallBusy ? .checking : packetFirewallState
        }
        return .resolve(isEnabled: isEnabled, isSettingUp: isBusy,
                 isInitialCheck: time.timeIntervalSince(firstHealthCheck) < 3,
                 health: health, healthIsFresh: time.timeIntervalSince(lastHealth) < 3,
                 configurationMatches: health?.configurationRevision == applied.revision)
    }

    var canLaunchDesktop: Bool { protectionState.allowsDesktopLaunch(hasVerifiedVPN: hasConnectedVPN) }
    var hasConnectedVPN: Bool { detectedVPN.isAvailable && !detectedVPN.trustedTunnels.isEmpty }
    var desktopTimeZoneSelectionLabel: String { matchesVPNTimeZone ? "Match with VPN" : desktopTimeZone.label }
    var desktopTimeZoneCaption: String {
        if isLaunchingClaude { return matchesVPNTimeZone ? "Matching the VPN timezone before launch…" : "Opening Claude Desktop…" }
        if matchingVPNTimeZone { return "Finding the VPN exit timezone…" }
        if let timeZoneMessage { return timeZoneMessage }
        if claudeIsRunning { return "Quit Claude, then open it here to apply." }
        if !hasConnectedVPN { return "Connect a verified VPN to open Claude." }
        if !canLaunchDesktop { return "Launch requires active traffic protection." }
        if matchesVPNTimeZone {
            return matchedVPNTimeZone.map { "VPN estimate: \($0.label). Applies on next launch." }
                ?? "Matches the VPN exit when opened here."
        }
        return "Applies when opened here. Mac timezone stays unchanged."
    }
    var headline: String {
        switch protectionState {
        case .off: return "Off"
        case .settingUp: return "Setup required"
        case .checking: return "Checking…"
        case .needsAttention: return "Needs attention"
        case .blocked: return "Blocked"
        case .ready: return "VPN only"
        }
    }

    var detail: String {
        if usesPacketFilter {
            switch protectionState {
            case .off: return "Restrict Anthropic’s published addresses to your VPN. Administrator approval required."
            case .settingUp, .checking: return "Checking the firewall. Approve the macOS prompt if it appears."
            case .needsAttention: return "The firewall status could not be verified. Apply the rules again to retry."
            case .blocked:
                return hasConnectedVPN ? "Anthropic’s published addresses are blocked."
                    : "Anthropic’s published addresses stay blocked until a VPN connects."
            case .ready: return "Anthropic’s published addresses can only use verified VPN tunnels."
            }
        }
        switch protectionState {
        case .off: return "Enable protection to block Claude whenever your VPN disconnects."
        case .settingUp: return "Approve Anti-Claude’s network extension and filter when macOS asks."
        case .checking: return "Waiting for the network filter to respond."
        case .needsAttention: return "We can’t confirm that protection is working. Check the network filter in System Settings."
        case .blocked:
            if health?.vpnDetection.services.contains(where: { $0.state == .connected }) == true {
                return "Claude stays blocked until Anti-Claude can verify the VPN tunnel."
            }
            return "Connect a VPN to access Claude. Protection will resume automatically."
        case .ready:
            return "Using \(health?.vpnDetection.providerLabel ?? detectedVPN.providerLabel). Claude is blocked if your VPN disconnects."
        }
    }

    var vpnSubtitle: String {
        guard detectedVPN.isAvailable else { return "macOS VPN details are unavailable" }
        if !detectedVPN.connectedServices.isEmpty { return detectedVPN.providerLabel }
        if let service = detectedVPN.services.first(where: { $0.state == .connected }) { return service.name }
        if let service = detectedVPN.services.first(where: { $0.state == .connecting }) { return service.name }
        return "Connect with your VPN app"
    }

    var vpnStatus: String {
        guard detectedVPN.isAvailable else { return "Unable to read VPN status" }
        if hasConnectedVPN { return "VPN connected" }
        if detectedVPN.services.contains(where: { $0.state == .connected }) { return "VPN unverified" }
        if detectedVPN.services.contains(where: { $0.state == .connecting }) { return "Connecting to VPN…" }
        return "VPN disconnected"
    }

    override init() {
        let extensionURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Library/SystemExtensions/AntiClaudeFilter.systemextension")
        let service = Bundle.main.object(forInfoDictionaryKey: "GuardMachServiceName") as? String
        usesPacketFilter = !FileManager.default.fileExists(atPath: extensionURL.path) || service == nil || service?.contains("$(") == true
        super.init()
        coreRangeObserver = coreRanges.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        vpnMonitor = VPNMonitor { [weak self] snapshot in
            Task { @MainActor in
                guard let self, self.detectedVPN != snapshot else { return }
                let previous = self.detectedVPN.trustedTunnels
                self.detectedVPN = snapshot
                if previous != snapshot.trustedTunnels {
                    self.coreRanges.vpnChanged(snapshot)
                    self.invalidateVPNTimeZone()
                    if self.matchesVPNTimeZone && !self.isLaunchingClaude && snapshot.trustedTunnels.count == 1 {
                        self.refreshVPNTimeZone()
                    }
                }
            }
        }
        if usesPacketFilter { refreshPacketFirewall() }
        else { Task { await reload() } }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                if self.protectionState(at: now) != self.protectionState { self.objectWillChange.send() }
                self.currentTime = now
                let running = !NSRunningApplication
                    .runningApplications(withBundleIdentifier: DesktopLauncher.claudeBundleIdentifier).isEmpty
                if self.claudeIsRunning != running { self.claudeIsRunning = running }
                if self.usesPacketFilter { self.refreshPacketFirewall() }
                else { self.pollHealth() }
            }
        }
        NotificationCenter.default.addObserver(forName: .NEFilterConfigurationDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.usesPacketFilter else { return }
                await self.reload()
            }
        }
        #if canImport(Sparkle)
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
            updaterController = controller
            updaterObserver = controller.updater.publisher(for: \.canCheckForUpdates).sink { [weak self] canCheck in
                self?.canCheckForUpdates = canCheck
            }
            controller.updater.automaticallyChecksForUpdates = automaticUpdates
            controller.startUpdater()
        }
        #endif
        configureAutomaticUpdates()
    }

    func setPacketFirewallMode(_ mode: PacketFirewallMode) {
        guard usesPacketFilter, !packetFirewallBusy, !firewallLoginBusy else { return }
        packetFirewallBusy = true
        packetFirewallError = nil
        Task {
            defer { packetFirewallBusy = false }
            do {
                try await Task.detached(priority: .userInitiated) { try PacketFirewall.apply(mode) }.value
                refreshPacketFirewall()
            } catch is CancellationError {
                return
            } catch {
                packetFirewallError = error.localizedDescription
            }
        }
    }

    var startsFirewallAtLogin: Bool { firewallLoginAccount == getuid() }
    var firewallLoginBelongsToAnotherAccount: Bool { firewallLoginAccount != nil && !startsFirewallAtLogin }

    func refreshFirewallLogin() {
        let account = PacketFirewallLogin.configuredUserID()
        if firewallLoginAccount != account { firewallLoginAccount = account }
    }

    func setFirewallLogin(_ enabled: Bool) {
        guard usesPacketFilter, !firewallLoginBusy, !packetFirewallBusy,
              !firewallLoginBelongsToAnotherAccount, enabled != startsFirewallAtLogin else { return }
        firewallLoginBusy = true
        firewallLoginError = nil
        Task {
            defer {
                refreshFirewallLogin()
                firewallLoginBusy = false
            }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try PacketFirewall.setStartAtLogin(enabled)
                }.value
            } catch is CancellationError {
                return
            } catch {
                firewallLoginError = error.localizedDescription
            }
        }
    }

    private func refreshPacketFirewall() {
        let state: ProtectionState
        if let data = try? Data(contentsOf: PacketFirewallStatus.statusURL) {
            state = (try? JSONDecoder().decode(PacketFirewallStatus.self, from: data))?
                .protectionState(hasVerifiedVPN: hasConnectedVPN) ?? .needsAttention
        } else {
            // The older preview could leave active PF rules without a status file.
            state = FileManager.default.fileExists(atPath: PacketFirewallStatus.directory.path) ? .needsAttention : .off
        }
        if packetFirewallState != state { packetFirewallState = state }
    }

    func setAutomaticUpdates(_ enabled: Bool) {
        automaticUpdates = enabled
        UserDefaults.standard.set(enabled, forKey: "automaticUpdateChecks")
        configureAutomaticUpdates()
    }

    func setDesktopTimeZone(_ timeZone: DesktopTimeZone) {
        guard !isLaunchingClaude else { return }
        matchesVPNTimeZone = false
        UserDefaults.standard.set(false, forKey: "matchVPNTimeZone")
        invalidateVPNTimeZone()
        desktopTimeZone = timeZone
        UserDefaults.standard.set(timeZone.identifier, forKey: "claudeDesktopTimeZone")
    }

    var hasVPNTimeZoneConsent: Bool {
        UserDefaults.standard.bool(forKey: "vpnTimeZoneLookupConsent")
    }

    func enableVPNTimeZoneMatching() {
        guard !isLaunchingClaude else { return }
        UserDefaults.standard.set(true, forKey: "vpnTimeZoneLookupConsent")
        UserDefaults.standard.set(true, forKey: "matchVPNTimeZone")
        matchesVPNTimeZone = true
        refreshVPNTimeZone()
    }

    private func invalidateVPNTimeZone() {
        vpnTimeZoneTask?.cancel()
        vpnTimeZoneTask = nil
        vpnTimeZoneGeneration = UUID()
        matchedVPNTimeZone = nil
        timeZoneMessage = nil
        matchingVPNTimeZone = false
    }

    private func lookupTunnel() throws -> TunnelInterface {
        let tunnels = VPNDetector.capture().trustedTunnels
        guard !tunnels.isEmpty else { throw VPNTimeZoneClient.LookupError.noVerifiedTunnel }
        guard tunnels.count == 1 else { throw VPNTimeZoneClient.LookupError.ambiguousTunnel }
        return tunnels[0]
    }

    func refreshVPNTimeZone() {
        guard matchesVPNTimeZone, !matchingVPNTimeZone, !isLaunchingClaude else { return }
        invalidateVPNTimeZone()
        let generation = vpnTimeZoneGeneration
        matchingVPNTimeZone = true
        timeZoneMessage = nil
        vpnTimeZoneTask = Task {
            defer { if generation == vpnTimeZoneGeneration { matchingVPNTimeZone = false } }
            do {
                let tunnel = try lookupTunnel()
                let result = try await VPNTimeZoneClient.lookup(tunnel: tunnel)
                guard generation == vpnTimeZoneGeneration, matchesVPNTimeZone else { return }
                matchedVPNTimeZone = result.timeZone
            } catch {
                guard generation == vpnTimeZoneGeneration else { return }
                timeZoneMessage = (error as? LocalizedError)?.errorDescription ?? "VPN timezone lookup unavailable. Choose a manual timezone."
            }
        }
    }

    func openClaudeDesktop() {
        guard !isLaunchingClaude, !matchingVPNTimeZone else { return }
        guard protectionState == .ready else {
            timeZoneMessage = "Active traffic protection is required before opening Claude here."
            return
        }
        guard hasConnectedVPN else {
            timeZoneMessage = "Connect a VPN before opening Claude here."
            return
        }
        isLaunchingClaude = true
        timeZoneMessage = nil
        Task {
            defer { isLaunchingClaude = false }
            do {
                var requestedTimeZone = desktopTimeZone
                var matchedTunnel: TunnelInterface?
                if matchesVPNTimeZone {
                    let tunnel = try lookupTunnel()
                    let result = try await VPNTimeZoneClient.lookup(tunnel: tunnel)
                    matchedTunnel = tunnel
                    requestedTimeZone = result.timeZone
                }
                // A VPN lookup can outlive the firewall session.
                if usesPacketFilter { refreshPacketFirewall() }
                let vpn = VPNDetector.capture()
                guard vpn.isAvailable, !vpn.trustedTunnels.isEmpty else { throw VPNTimeZoneClient.LookupError.noVerifiedTunnel }
                if let matchedTunnel {
                    guard vpn.trustedTunnels == [matchedTunnel] else { throw VPNTimeZoneClient.LookupError.tunnelChanged }
                    matchedVPNTimeZone = requestedTimeZone
                }
                guard protectionState(at: Date()) == .ready else {
                    timeZoneMessage = "Active traffic protection is required before opening Claude here."
                    return
                }
                try await DesktopLauncher.launch(timeZone: requestedTimeZone)
            }
            catch {
                timeZoneMessage = (error as? LocalizedError)?.errorDescription ?? "Could not open Claude with the requested timezone."
            }
        }
    }

    private func configureAutomaticUpdates() {
        #if canImport(Sparkle)
        if let updater = updaterController?.updater {
            if updater.automaticallyChecksForUpdates != automaticUpdates {
                updater.automaticallyChecksForUpdates = automaticUpdates
            }
            return
        }
        #endif
        updateTimer?.invalidate()
        updateTimer = nil
        guard automaticUpdates else { return }
        checkForUpdates()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkForUpdates() }
        }
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
        if let updater = updaterController?.updater {
            if updater.canCheckForUpdates { updater.checkForUpdates() }
            return
        }
        #endif
        guard !checkingUpdates else { return }
        checkingUpdates = true
        updateMessage = "Checking GitHub…"
        Task {
            defer { checkingUpdates = false }
            do {
                availableUpdate = try await ReleaseUpdateClient.check(currentVersion: releaseVersion)
                updateMessage = availableUpdate.map { "Update \($0.version.display) available" } ?? "You’re up to date"
            } catch {
                // Keep a previously validated update available after a transient error.
                updateMessage = availableUpdate.map { "Update \($0.version.display) available" } ?? "Update check unavailable"
            }
        }
    }

    func openAvailableUpdate() {
        guard let availableUpdate else { return }
        NSWorkspace.shared.open(availableUpdate.pageURL)
    }

    func install() {
        guard !isBusy, !usesPacketFilter else { return }
        isBusy = true
        message = nil
        let request = OSSystemExtensionRequest.activationRequest(
            forExtensionWithIdentifier: GuardConstants.extensionIdentifier, queue: .main)
        request.delegate = self
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    private func ownsConfiguration(_ config: NEFilterProviderConfiguration?) -> Bool {
        config?.filterDataProviderBundleIdentifier == GuardConstants.extensionIdentifier
            && config?.filterPacketProviderBundleIdentifier == GuardConstants.extensionIdentifier
    }

    private func saveConfiguration() async throws {
        let manager = NEFilterManager.shared()
        try await manager.loadFromPreferences()
        guard manager.providerConfiguration == nil || ownsConfiguration(manager.providerConfiguration) else {
            throw NSError(domain: "AntiClaude", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "Another network filter configuration was returned. Anti-Claude has left it unchanged."])
        }
        let config = NEFilterProviderConfiguration()
        config.filterSockets = true
        config.filterPackets = true
        config.filterDataProviderBundleIdentifier = GuardConstants.extensionIdentifier
        config.filterPacketProviderBundleIdentifier = GuardConstants.extensionIdentifier
        config.vendorConfiguration = GuardConfiguration().vendorDictionary
        manager.providerConfiguration = config
        manager.localizedDescription = "Anti-Claude"
        manager.isEnabled = true
        health = nil
        lastHealth = .distantPast
        invalidateConnection()
        try await manager.saveToPreferences()
        await reload()
    }

    func disable() {
        guard !isBusy, !usesPacketFilter else { return }
        Task {
            isBusy = true
            defer { isBusy = false }
            do {
                let manager = NEFilterManager.shared()
                try await manager.loadFromPreferences()
                guard ownsConfiguration(manager.providerConfiguration) else { await reload(); return }
                manager.isEnabled = false
                try await manager.saveToPreferences()
                await reload()
                message = "Network protection is disabled."
            } catch { message = error.localizedDescription }
        }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }

    func setLogin(_ enabled: Bool) {
        guard !usesPacketFilter else { return }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { message = error.localizedDescription }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func reload() async {
        do {
            let manager = NEFilterManager.shared()
            try await manager.loadFromPreferences()
            let enabled = ownsConfiguration(manager.providerConfiguration) && manager.isEnabled
            if enabled && !isEnabled { firstHealthCheck = Date() }
            isEnabled = enabled
            applied = .decode(manager.providerConfiguration?.vendorConfiguration)
            if !enabled { health = nil; invalidateConnection() }
            pollHealth()
        } catch {
            isEnabled = false
            health = nil
            invalidateConnection()
            message = error.localizedDescription
        }
    }

    private func invalidateConnection() {
        connectionGeneration = UUID()
        xpc?.invalidate()
        xpc = nil
        pendingHealthRequest = nil
    }

    private func pollHealth() {
        guard !usesPacketFilter, isEnabled,
              let name = Bundle.main.object(forInfoDictionaryKey: "GuardMachServiceName") as? String,
              !name.contains("$(") else { return }
        if pendingHealthRequest != nil {
            guard Date().timeIntervalSince(requestStarted) >= 2 else { return }
            health = nil
            invalidateConnection()
        }
        if xpc == nil {
            let generation = connectionGeneration
            let connection = NSXPCConnection(machServiceName: name, options: .privileged)
            connection.remoteObjectInterface = NSXPCInterface(with: GuardStatusProtocol.self)
            connection.invalidationHandler = { [weak self] in
                Task { @MainActor in
                    guard let self, self.connectionGeneration == generation else { return }
                    self.health = nil
                    self.invalidateConnection()
                }
            }
            connection.interruptionHandler = connection.invalidationHandler
            connection.resume()
            xpc = connection
        }
        let requestID = UUID()
        pendingHealthRequest = requestID
        requestStarted = Date()
        let proxy = xpc?.remoteObjectProxyWithErrorHandler { [weak self] _ in
            Task { @MainActor in
                guard let self, self.pendingHealthRequest == requestID else { return }
                self.health = nil
                self.invalidateConnection()
            }
        } as? GuardStatusProtocol
        guard let proxy else { pendingHealthRequest = nil; return }
        proxy.readHealth { [weak self] data in
            Task { @MainActor in
                guard let self, self.pendingHealthRequest == requestID else { return }
                self.pendingHealthRequest = nil
                let health = try? JSONDecoder().decode(ProviderHealth.self, from: data)
                if self.health == health, self.currentTime.timeIntervalSince(self.lastHealth) >= 3 {
                    self.objectWillChange.send()
                }
                self.lastHealth = Date()
                if self.health != health { self.health = health }
            }
        }
    }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        Task { @MainActor in message = "Open System Settings and approve Anti-Claude under Login Items & Extensions." }
    }
    nonisolated func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                            withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction { .replace }
    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        Task { @MainActor in isBusy = false; message = error.localizedDescription }
    }
    nonisolated func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        Task { @MainActor in
            defer { isBusy = false }
            guard result == .completed else { message = "Restart your Mac to finish setup."; return }
            do {
                try await saveConfiguration()
                message = "Protection enabled. Reopen Claude and your browsers before testing."
            } catch { message = error.localizedDescription }
        }
    }
}
