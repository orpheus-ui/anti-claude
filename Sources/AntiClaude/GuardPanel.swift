import SwiftUI
import AppKit
#if SWIFT_PACKAGE
import GuardCore
#endif

struct GuardPanel: View {
    private enum Page { case overview, timeZone, connections, settings, turnOffFirewall, vpnTimeZoneConsent }
    private static let panelSize = CGSize(width: 376, height: 384)

    @ObservedObject var model: AppModel
    @State private var page = Page.overview

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch page {
            case .overview: overview
            case .timeZone:
                DesktopTimeZonePicker(
                    selection: model.matchesVPNTimeZone ? nil : model.desktopTimeZone,
                    onClose: { page = .overview },
                    onSelect: { zone in
                        model.setDesktopTimeZone(zone)
                        page = .overview
                    },
                    onMatch: {
                        guard !model.isLaunchingClaude else { return }
                        if !model.hasVPNTimeZoneConsent {
                            page = .vpnTimeZoneConsent
                            return
                        }
                        page = .overview
                        if !model.matchesVPNTimeZone { model.enableVPNTimeZoneMatching() }
                    }
                )
            case .connections: connections
            case .settings: settings
            case .turnOffFirewall: turnOffFirewall
            case .vpnTimeZoneConsent: vpnTimeZoneConsent
            }
        }
        .padding(16)
        // The menu bar window's shadow is anchored to this outer size. Page content
        // scrolls inside it so navigation and status changes never resize the window.
        .frame(width: Self.panelSize.width, height: Self.panelSize.height, alignment: .topLeading)
        .onDisappear {
            // A click outside the panel dismisses a pending confirmation.
            if page == .turnOffFirewall { page = firewallPage }
            if page == .vpnTimeZoneConsent { page = .timeZone }
        }
    }

    private var firewallPage: Page { model.usesPacketFilter ? .overview : .settings }

    private var turnOffFirewall: some View {
        confirmation("Turn off the firewall?", message: "Claude could connect directly without a VPN.") {
            Button("Keep on", role: .cancel) { page = firewallPage }
                .keyboardShortcut(.cancelAction)
            Button("Turn off", role: .destructive) {
                page = firewallPage
                if model.usesPacketFilter { model.setPacketFirewallMode(.stop) }
                else { model.disable() }
            }
            .disabled(model.packetFirewallBusy || model.firewallLoginBusy || model.isBusy)
        }
    }

    private var vpnTimeZoneConsent: some View {
        confirmation(
            "Match timezone with VPN?",
            message: "Cloudflare DNS and ipapi.is receive your VPN’s public IP to estimate its timezone. Checks run when your VPN changes or when you open Claude. Choose a manual timezone to turn matching off."
        ) {
            Button("Cancel", role: .cancel) { page = .timeZone }
                .keyboardShortcut(.cancelAction)
            Button("Enable matching") {
                page = .overview
                model.enableVPNTimeZoneMatching()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func confirmation<Actions: View>(_ title: String, message: String,
                                              @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                actions()
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("Anti-Claude").font(.headline).accessibilityAddTraits(.isHeader)
                Text("v\(model.releaseVersion.display)")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Version \(model.releaseVersion.display)")
                Spacer()
                Button { page = .settings } label: {
                    Image(systemName: "gearshape")
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Settings")
                .help("Settings")
            }

            ScrollView {
                overviewContent
            }
            .defaultScrollAnchor(.top)
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            vpnCard
            firewallCard
            timezoneCard
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    private var vpnCard: some View {
        Button { page = .connections } label: {
            HStack(spacing: 12) {
                Image(systemName: model.hasConnectedVPN ? "network" : "network.slash")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(model.hasConnectedVPN ? Color.green : .secondary)
                    .frame(width: 40, height: 40)
                    .background((model.hasConnectedVPN ? Color.green : .secondary).opacity(0.13),
                                in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.vpnStatus)
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                    Text(model.vpnSubtitle)
                        .font(.callout).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowStyle())
        .background(
            (model.hasConnectedVPN ? Color.green : Color.primary).opacity(model.hasConnectedVPN ? 0.08 : 0.045),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder((model.hasConnectedVPN ? Color.green : Color.primary).opacity(0.14))
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows configured VPN connections")
    }

    private var firewallCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Label("Claude firewall", systemImage: "shield")
                    .font(.callout.weight(.semibold))
                Spacer(minLength: 4)
                Label(model.headline, systemImage: statusSymbol)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(statusTint.opacity(0.13), in: Capsule())
                    .accessibilityLabel("Firewall status, \(model.headline)")
            }
            Text(model.packetFirewallError ?? model.detail)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            protectionAction
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }

    private var timezoneCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { page = .timeZone } label: {
                PanelRow(title: "Desktop timezone", subtitle: model.desktopTimeZoneSelectionLabel, symbol: "clock")
            }
            .buttonStyle(PanelRowStyle())
            .disabled(model.isLaunchingClaude)
            Button(model.isLaunchingClaude ? "Opening…" : "Open Claude Desktop", action: model.openClaudeDesktop)
                .disabled(model.isLaunchingClaude || model.matchingVPNTimeZone || model.claudeIsRunning || !model.canLaunchDesktop)
            if model.matchesVPNTimeZone {
                Button("Refresh VPN timezone", action: model.refreshVPNTimeZone)
                    .disabled(model.matchingVPNTimeZone || model.isLaunchingClaude || !model.hasConnectedVPN)
            }
            Text(model.desktopTimeZoneCaption)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var protectionAction: some View {
        if model.usesPacketFilter {
            HStack(spacing: 8) {
                if model.packetFirewallBusy {
                    ProgressView().controlSize(.small)
                } else if model.packetFirewallState == .off {
                    Button("Enable firewall") { model.setPacketFirewallMode(.automatic) }
                        .buttonStyle(.borderedProminent)
                } else {
                    if model.packetFirewallState == .needsAttention
                        || (model.packetFirewallState == .blocked && model.hasConnectedVPN) {
                        Button("Retry") { model.setPacketFirewallMode(.automatic) }
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Turn off…") { page = .turnOffFirewall }
                        .buttonStyle(.bordered)
                }
                Spacer(minLength: 0)
            }
            .controlSize(.small)
            .disabled(model.firewallLoginBusy)
        } else if model.protectionState == .needsAttention || model.protectionState == .settingUp {
            Button("Open System Settings", action: model.openSystemSettings)
        } else if !model.isEnabled {
            Button("Enable firewall", action: model.install)
                .buttonStyle(.borderedProminent)
                .disabled(model.isBusy)
        }
    }

    private var connections: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelBackHeader(title: "VPN connections", action: { page = .overview })
            ScrollView {
                if model.detectedVPN.services.isEmpty {
                    Text(model.detectedVPN.isAvailable ? "No VPNs configured in macOS." : "VPN status is unavailable.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(model.detectedVPN.services) { service in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(service.name).frame(maxWidth: .infinity, alignment: .leading)
                                Text(connectionStatus(for: service)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                            }
                            .font(.callout)
                        }
                    }
                    .padding(.trailing, 6)
                }
            }
            Divider()
            Text("Connect through your VPN app. Anti-Claude detects its macOS tunnel automatically.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelBackHeader(title: "Settings", action: { page = .overview })
            ScrollView {
                settingsContent
            }
            Divider()
            HStack {
                if model.isEnabled {
                    Button("Disable protection…") { page = .turnOffFirewall }
                        .disabled(model.isBusy)
                }
                Spacer()
                Button("Quit Anti-Claude") { NSApplication.shared.terminate(nil) }
            }
        }
        .controlSize(.small)
        .onAppear(perform: model.refreshFirewallLogin)
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.usesPacketFilter {
                Toggle("Start firewall at login",
                       isOn: Binding(get: { model.startsFirewallAtLogin }, set: model.setFirewallLogin))
                    .toggleStyle(.switch)
                    .disabled(model.firewallLoginBusy || model.packetFirewallBusy || model.firewallLoginBelongsToAnotherAccount)
                Text(firewallLoginDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: model.setLogin))
                    .disabled(model.isBusy)
            }
            Divider()
            Text(model.installedVersionLabel)
                .font(.callout.weight(.semibold))
                .textSelection(.enabled)
            Toggle("Automatic app update checks", isOn: Binding(get: { model.automaticUpdates }, set: model.setAutomaticUpdates))
            if model.supportsInAppUpdates {
                Button("Check for Updates…", action: model.checkForUpdates)
                    .disabled(!model.canCheckForUpdates)
            } else {
                HStack(spacing: 10) {
                    Text(model.updateMessage).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    if model.availableUpdate != nil {
                        Button("View release", action: model.openAvailableUpdate)
                    } else {
                        Button(model.checkingUpdates ? "Checking…" : "Check now", action: model.checkForUpdates)
                            .disabled(model.checkingUpdates)
                    }
                }
                .font(.caption)
            }
            Divider()
            Toggle("Automatic Claude IP source checks", isOn: Binding(get: { model.coreRanges.automatic }, set: model.coreRanges.setAutomatic))
            HStack(spacing: 10) {
                Text(model.coreRanges.status).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                Button("Check source", action: model.coreRanges.check)
                    .disabled(model.coreRanges.checking || !model.hasConnectedVPN)
            }
            .font(.caption)
        }
    }

    private var firewallLoginDescription: String {
        if model.firewallLoginBusy { return "Waiting for administrator approval…" }
        if let error = model.firewallLoginError { return error }
        if model.firewallLoginBelongsToAnotherAccount {
            return "Firewall startup is enabled for another account on this Mac."
        }
        if model.startsFirewallAtLogin { return "The firewall starts when you sign in to this Mac." }
        return "Starts the firewall now and whenever you sign in. Administrator approval is required."
    }

    private var statusSymbol: String {
        switch model.protectionState {
        case .off: return "shield"
        case .settingUp, .checking: return "clock"
        case .needsAttention: return "exclamationmark.triangle"
        case .blocked: return "lock.shield"
        case .ready: return "checkmark.shield"
        }
    }

    private var statusTint: Color {
        switch model.protectionState {
        case .needsAttention, .blocked: return .orange
        case .ready: return .green
        case .off, .settingUp, .checking: return .secondary
        }
    }

    private func connectionStatus(for service: VPNService) -> String {
        if service.state == .connected && !model.detectedVPN.connectedServices.contains(service) {
            return "Tunnel unverified"
        }
        return service.state.label
    }
}

struct PanelBackHeader: View {
    let title: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Button(action: action) {
                Image(systemName: "chevron.left").frame(width: 25, height: 24)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Back")
            .help("Back")
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
        }
    }
}

struct PanelRow: View {
    let title: String
    var subtitle: String?
    var symbol: String?
    var value: String?
    var selected = false
    var opensPage = true

    var body: some View {
        HStack(spacing: 10) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 17)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            if selected || opensPage {
                Image(systemName: selected ? "checkmark" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct PanelRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverFill(pressed: configuration.isPressed) { configuration.label }
    }

    private struct HoverFill<Content: View>: View {
        let pressed: Bool
        @ViewBuilder let content: () -> Content
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovered = false

        var body: some View {
            content()
                .background(.primary.opacity(isEnabled ? (pressed ? 0.12 : hovered ? 0.07 : 0) : 0),
                            in: RoundedRectangle(cornerRadius: 7))
                .onHover { hovered = $0 }
                .opacity(isEnabled ? 1 : 0.55)
        }
    }
}
