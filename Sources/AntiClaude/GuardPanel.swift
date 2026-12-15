import SwiftUI
import AppKit
#if SWIFT_PACKAGE
import GuardCore
#endif

struct GuardPanel: View {
    private enum Page { case overview, timeZone, connections, settings }
    private static let panelSize = CGSize(width: 376, height: 384)

    @ObservedObject var model: AppModel
    @State private var page = Page.overview

    var body: some View {
        Group {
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
                        page = .overview
                        if !model.matchesVPNTimeZone { model.requestVPNTimeZoneMatching() }
                    }
                )
            case .connections: connections
            case .settings: settings
            }
        }
        .padding(16)
        // The menu bar window's shadow is anchored to this outer size. Page content
        // scrolls inside it so navigation and status changes never resize the window.
        .frame(width: Self.panelSize.width, height: Self.panelSize.height, alignment: .topLeading)
        .alert("Match timezone with VPN?", isPresented: $model.showVPNTimeZoneConsent) {
            Button("Enable matching", action: model.enableVPNTimeZoneMatching)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Cloudflare DNS and ipapi.is receive your VPN’s public IP to estimate its timezone. Checks run when your VPN changes or when you open Claude. Choose a manual timezone to turn matching off.")
        }
        .alert("Disable network protection?", isPresented: $model.showDisableConfirmation) {
            Button("Keep protection", role: .cancel) {}
            Button("Disable", role: .destructive, action: model.disable)
        } message: {
            Text("Claude could connect directly without a VPN. The browser companion may still show its warning page.")
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("Anti-Claude").font(.headline).accessibilityAddTraits(.isHeader)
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
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Label(model.headline, systemImage: statusSymbol)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .symbolRenderingMode(.hierarchical)
                Text(model.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(statusTint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(statusTint.opacity(0.17))
            }
            .accessibilityElement(children: .combine)

            protectionAction

            VStack(spacing: 0) {
                Button { page = .connections } label: {
                    PanelRow(title: "VPN connection", subtitle: model.vpnName,
                             symbol: "network", value: model.vpnStatus)
                }
                .buttonStyle(PanelRowStyle())
                Divider().padding(.horizontal, 10)
                Button { page = .timeZone } label: {
                    PanelRow(title: "Desktop timezone", subtitle: model.desktopTimeZoneSelectionLabel,
                             symbol: "clock")
                }
                .buttonStyle(PanelRowStyle())
                .disabled(model.isLaunchingClaude)
            }
            .padding(3)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 8) {
                if !model.isPreview {
                    Button(model.isLaunchingClaude ? "Opening…" : "Open Claude Desktop", action: model.openClaudeDesktop)
                        .disabled(model.isLaunchingClaude || model.matchingVPNTimeZone || model.claudeIsRunning || !model.canAccess)
                }
                if model.matchesVPNTimeZone {
                    Button("Refresh VPN timezone", action: model.refreshVPNTimeZone)
                        .disabled(model.matchingVPNTimeZone || model.isLaunchingClaude || !model.hasConnectedVPN)
                }
                Text(model.desktopTimeZoneCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private var protectionAction: some View {
        if model.isPreview {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button("Block now") { model.runFirewallTest(.block) }
                        .buttonStyle(.borderedProminent)
                    Button("Use current VPN") { model.runFirewallTest(.currentVPN) }
                        .disabled(!model.hasConnectedVPN)
                    Spacer()
                    Button("Stop test") { model.runFirewallTest(.stop) }
                }
                .controlSize(.small)
                .disabled(model.firewallTestBusy)
                if model.firewallTestBusy {
                    Text("Waiting for administrator approval or updating rules…")
                        .font(.caption).foregroundStyle(.secondary)
                } else if let status = model.firewallTestStatus {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if model.protectionState == .needsAttention || model.protectionState == .settingUp {
            Button("Open System Settings", action: model.openSystemSettings)
        } else if !model.isPreview && !model.isEnabled {
            Button(action: model.install) {
                Text("Enable protection").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.large)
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
                    Button("Disable protection…") { model.showDisableConfirmation = true }
                        .disabled(model.isBusy)
                }
                Spacer()
                Button("Quit Anti-Claude") { NSApplication.shared.terminate(nil) }
            }
        }
        .controlSize(.small)
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: model.setLogin))
                .disabled(model.isPreview || model.isBusy)
            if model.isPreview {
                Text("Start at login is available in the enforcement build.").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Toggle("Automatic app update checks", isOn: Binding(get: { model.automaticUpdates }, set: model.setAutomaticUpdates))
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

    private var statusSymbol: String {
        switch model.protectionState {
        case .preview: return "eye"
        case .off: return "shield"
        case .settingUp, .checking: return "clock"
        case .needsAttention: return "exclamationmark.triangle"
        case .blocked: return "lock.shield"
        case .ready: return "checkmark.shield"
        }
    }

    private var statusTint: Color {
        switch model.protectionState {
        case .preview, .needsAttention, .blocked: return .orange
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
