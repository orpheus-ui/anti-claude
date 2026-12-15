import Foundation
import NetworkExtension
import Security
#if SWIFT_PACKAGE
import GuardCore
#endif

final class DataProvider: NEFilterDataProvider {
    private let runtime = GuardRuntime.shared
    private let policy = GuardPolicy()

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        runtime.setDataReady(false)
        runtime.configureData(.decode(filterConfiguration.vendorConfiguration))
        // The default loopback action is allow, so explicit loopback rules are required
        // to prevent a local HTTP/SOCKS proxy from bypassing the VPN requirement.
        let rules = [("127.0.0.1", 8), ("::1", 128)].map { address, prefix in
            NEFilterRule(networkRule: NENetworkRule(
                destinationNetwork: NWHostEndpoint(hostname: address, port: "0"),
                prefix: prefix, protocol: .any), action: .filterData)
        }
        apply(NEFilterSettings(rules: rules, defaultAction: .filterData)) { [weak self] error in
            self?.runtime.setDataReady(error == nil)
            completionHandler(error)
        }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        runtime.setDataReady(false)
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        guard needsGuard(flow) else { return .allow() }
        guard register(flow) else { return .drop() }
        // Never permanently allow guarded flows. Recheck subsequent chunks; the packet
        // provider additionally enforces the actual interface in both directions.
        return .filterDataVerdict(withFilterInbound: true, peekInboundBytes: 1,
                                  filterOutbound: true, peekOutboundBytes: 1)
    }

    override func handleInboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int,
                                    readBytes: Data) -> NEFilterDataVerdict {
        verdict(flow, count: readBytes.count)
    }

    override func handleOutboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int,
                                     readBytes: Data) -> NEFilterDataVerdict {
        verdict(flow, count: readBytes.count)
    }

    override func handleInboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        register(flow) ? .allow() : .drop()
    }

    override func handleOutboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        register(flow) ? .allow() : .drop()
    }

    private func verdict(_ flow: NEFilterFlow, count: Int) -> NEFilterDataVerdict {
        guard register(flow) else { return .drop() }
        return NEFilterDataVerdict(passBytes: count, peekBytes: 1)
    }

    private func needsGuard(_ flow: NEFilterFlow) -> Bool {
        let socket = flow as? NEFilterSocketFlow
        let endpoint = socket?.remoteEndpoint as? NWHostEndpoint
        let appToken = flow.sourceAppAuditToken
        let processToken = flow.sourceProcessAuditToken
        let identity = FlowIdentity(
            signingIdentifier: signingIdentifier(appToken),
            hostname: socket?.remoteHostname ?? flow.url?.host,
            remoteAddress: endpoint.flatMap { GuardIPAddress(text: $0.hostname) },
            processSigningIdentifier: processToken == appToken ? nil : signingIdentifier(processToken))
        return policy.scope(of: identity) != .unrelated
    }

    private func register(_ flow: NEFilterFlow) -> Bool {
        guard let socket = flow as? NEFilterSocketFlow,
              let endpoint = socket.remoteEndpoint as? NWHostEndpoint,
              let address = GuardIPAddress(text: endpoint.hostname), !address.isLoopback else { return false }
        return runtime.register(address: address)
    }

    private func signingIdentifier(_ auditToken: Data?) -> String? {
        guard let auditToken else { return nil }
        var code: SecCode?
        let attributes = [kSecGuestAttributeAudit: auditToken] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let info = information as? [String: Any] else { return nil }
        return info[kSecCodeInfoIdentifier as String] as? String
    }
}
