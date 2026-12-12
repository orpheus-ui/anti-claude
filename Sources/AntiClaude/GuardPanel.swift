import SwiftUI
import AppKit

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
            } label: {
                HStack {
                    Text("VPN details")
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .font(.system(size: 11)).foregroundStyle(.secondary)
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
}
