import SwiftUI
import AppKit
#if SWIFT_PACKAGE
import GuardCore
#endif

struct GuardPanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 9) {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(.orange)
                Text("anti-claude").font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                if model.isPreview {
                    Text("PREVIEW").font(.system(size: 9, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(.primary.opacity(0.06), in: Capsule()).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(model.headline).font(.system(size: 23, weight: .semibold))
                Text(model.detail).font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 13) {
                Text("VPN CONNECTION").font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.2).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Image(systemName: "network").font(.system(size: 24))
                        .foregroundStyle(model.detectedVPN.connectedServices.isEmpty ? Color.secondary : Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.vpnName).font(.system(size: 15, weight: .medium)).lineLimit(2)
                        Text(model.vpnStatus).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if !model.detectedVPN.connectedServices.isEmpty {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                Divider()
                Label("Any connected VPN · detected automatically", systemImage: "sparkle")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(15).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Desktop timezone").font(.system(size: 12, weight: .medium))
                    Spacer()
                    Menu {
                        Button(action: model.requestVPNTimeZoneMatching) {
                            if model.matchesVPNTimeZone { Label("Match with VPN", systemImage: "checkmark") }
                            else { Text("Match with VPN…") }
                        }
                        if model.matchesVPNTimeZone {
                            Button("Refresh VPN timezone", action: model.refreshVPNTimeZone)
                                .disabled(model.matchingVPNTimeZone || !model.hasConnectedVPN)
                        }
                        Divider()
                        timeZoneChoice(.system)
                        Divider()
                        Menu("Canada") {
                            ForEach(DesktopTimeZone.canada) { timeZoneChoice($0) }
                        }
                        Menu("All timezones") {
                            ForEach(DesktopTimeZone.regions, id: \.self) { region in
                                Menu(region) {
                                    ForEach(DesktopTimeZone.inRegion(region)) { timeZoneChoice($0) }
                                }
                            }
                        }
                    } label: { Text(model.desktopTimeZoneSelectionLabel).lineLimit(1) }
                    .menuStyle(.borderlessButton).controlSize(.small).frame(width: 155, height: 20)
                    .font(.system(size: 11))
                    .help(model.matchesVPNTimeZone ? "Estimate the timezone from the VPN exit IP" : (model.desktopTimeZone.identifier ?? "Use the Mac’s normal timezone at launch"))
                    .disabled(model.isLaunchingClaude)
                }
                .frame(height: 20)
                HStack {
                    Text(model.desktopTimeZoneCaption).lineLimit(2)
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 30, alignment: .topLeading)
                        .help(model.desktopTimeZoneCaption)
                    Button(model.isLaunchingClaude ? "Opening…" : "Open Claude", action: model.openClaudeDesktop)
                        .controlSize(.small)
                        .disabled(model.isLaunchingClaude || model.matchingVPNTimeZone || model.claudeIsRunning || !model.canAccess)
                        .help("Requires active traffic protection, a connected VPN, and a fully closed Claude Desktop app.")
                }
                Text("Experimental launch setting · timezone only, not location")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .alert("Match timezone with VPN?", isPresented: $model.showVPNTimeZoneConsent) {
                Button("Enable matching", action: model.enableVPNTimeZoneMatching)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Uses Cloudflare DNS and ipapi.is through your verified VPN to estimate its timezone. These services see the VPN’s public IP. Checks run when the VPN connection changes or you open Claude. The estimate can be inaccurate or rate-limited. Choose a manual timezone to stop matching.")
            }

            if !model.isPreview && !model.isEnabled {
                Button(action: model.install) {
                    Text(model.isBusy ? "Waiting for macOS…" : "Enable protection").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).tint(.orange).controlSize(.large).disabled(model.isBusy)
                Text("Recognized browsers also require your VPN. Browser proxies don’t count as a VPN.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if model.protectionState == .needsAttention || model.protectionState == .settingUp {
                Button("Open System Settings", action: model.openSystemSettings)
                    .buttonStyle(.bordered).frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: model.setLogin))
                    .toggleStyle(.switch).controlSize(.small).font(.system(size: 12))
                    .disabled(model.isPreview || model.isBusy)
                if model.isPreview {
                    Text("Available in the installed build").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            Menu {
                if model.detectedVPN.services.isEmpty {
                    Text(model.detectedVPN.isAvailable ? "No configured VPNs" : "VPN status unavailable")
                }
                ForEach(model.detectedVPN.services) { service in
                    Text("\(service.name) · \(service.state.label)")
                }
                Divider()
                Text("Any connected macOS VPN is accepted")
                Text(model.isPreview ? "Preview: no traffic blocking" : "Browser traffic also requires VPN")
                Divider()
                Toggle("Automatic update checks", isOn: Binding(get: { model.automaticUpdates }, set: model.setAutomaticUpdates))
                Divider()
                Text(model.coreRanges.status)
                Button("Check Claude IP source", action: model.coreRanges.check)
                    .disabled(model.coreRanges.checking || !model.hasConnectedVPN)
                Toggle("Automatic IP source checks", isOn: Binding(get: { model.coreRanges.automatic }, set: model.coreRanges.setAutomatic))
            } label: {
                HStack {
                    Text("VPN details")
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .font(.system(size: 11)).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(model.updateMessage).lineLimit(1)
                    .foregroundStyle(model.availableUpdate == nil ? Color.secondary : Color.orange)
                Spacer(minLength: 0)
                if model.availableUpdate != nil {
                    Button("View release", action: model.openAvailableUpdate)
                } else {
                    Button(model.checkingUpdates ? "Checking…" : "Check", action: model.checkForUpdates)
                        .disabled(model.checkingUpdates)
                }
            }
            .font(.system(size: 11)).buttonStyle(.plain).frame(height: 18)
            .help("Checks public GitHub releases at launch and every six hours. Change automatic checks in VPN details.")
            if let message = model.message {
                Text(message).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Divider()
            HStack {
                if model.isEnabled {
                    Button("Disable protection…") { model.showDisableConfirmation = true }.disabled(model.isBusy)
                } else if model.isPreview {
                    Text("VPN detection only · no traffic blocking")
                }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .help(model.isPreview ? "Quit the VPN detection preview." : "Network filtering continues when the installed app is closed.")
            }.font(.system(size: 11)).buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(22).frame(width: 365)
        .fixedSize(horizontal: false, vertical: true)
        .alert("Disable network protection?", isPresented: $model.showDisableConfirmation) {
            Button("Keep protection", role: .cancel) {}
            Button("Disable", role: .destructive) { model.disable() }
        } message: { Text("Claude could connect directly without a VPN. The browser companion may still show its warning page.") }
    }

    private func timeZoneChoice(_ timeZone: DesktopTimeZone) -> some View {
        Button { model.setDesktopTimeZone(timeZone) } label: {
            if !model.matchesVPNTimeZone && model.desktopTimeZone == timeZone {
                Label(timeZone.label, systemImage: "checkmark")
            } else {
                Text(timeZone.label)
            }
        }
    }
}
