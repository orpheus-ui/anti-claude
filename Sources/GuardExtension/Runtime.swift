import Foundation
import Network
#if SWIFT_PACKAGE
import GuardCore
#endif

/// Both providers must run in the same system-extension process. If macOS starts
/// them separately, readiness never becomes true and guarded flows stay blocked.
final class GuardRuntime: @unchecked Sendable {
    static let shared = GuardRuntime()
    private let lock = NSLock()
    private var configuration = GuardConfiguration()
    private var vpnDetection = VPNDetectionSnapshot()
    private var vpnUpdated = -Double.infinity
    private var verifiedTunnels: [TunnelInterface] = []
    private var packetPolicy = PacketPolicy()
    private var dataReady = false
    private var packetReady = false
    private var dataRevision: String?
    private var packetRevision: String?
    private var vpnMonitor: VPNMonitor?

    private init() {
        vpnMonitor = VPNMonitor { [weak self] current in
            self?.lock.withLock {
                self?.vpnDetection = current
                self?.verifiedTunnels = current.trustedTunnels
                self?.vpnUpdated = ProcessInfo.processInfo.systemUptime
            }
        }
    }

    func configureData(_ value: GuardConfiguration) {
        lock.withLock { configuration = value; dataRevision = value.revision }
    }
    func configurePacket(_ value: GuardConfiguration) {
        lock.withLock { configuration = value; packetRevision = value.revision }
    }
    private var providersAgree: Bool { dataRevision != nil && dataRevision == packetRevision }
    private var currentVPN: VPNDetectionSnapshot {
        ProcessInfo.processInfo.systemUptime - vpnUpdated < 2 ? vpnDetection : .init()
    }
    private var currentTunnels: [TunnelInterface] {
        ProcessInfo.processInfo.systemUptime - vpnUpdated < 2 ? verifiedTunnels : []
    }
    func setDataReady(_ value: Bool) { lock.withLock { dataReady = value } }
    func setPacketReady(_ value: Bool) { lock.withLock { packetReady = value } }

    func health() -> ProviderHealth {
        lock.withLock {
            ProviderHealth(dataReady: dataReady && providersAgree, packetReady: packetReady && providersAgree,
                           tunnelAvailable: !currentTunnels.isEmpty,
                           guardedAddressCount: packetPolicy.count, saturated: packetPolicy.saturated,
                           configurationRevision: configuration.revision, vpnDetection: currentVPN)
        }
    }

    func register(address: GuardIPAddress) -> Bool {
        lock.withLock {
            packetPolicy.guardAddress(address)
            return dataReady && packetReady && providersAgree && !packetPolicy.saturated
                && !currentTunnels.isEmpty
        }
    }

    func shouldDrop(_ packet: UnsafeRawBufferPointer, interfaceName: String, interfaceIndex: UInt32) -> Bool {
        lock.withLock {
            // Without attributable IP endpoints this scoped provider cannot decide
            // that a packet belongs to Claude. Do not turn parse failure into a
            // device-wide block; malformed-frame coverage needs OS integration tests.
            guard let endpoints = GuardIPAddress.endpoints(in: packet) else { return false }
            return packetPolicy.shouldDrop(source: endpoints.source, destination: endpoints.destination,
                                           interfaceName: interfaceName, interfaceIndex: interfaceIndex,
                                           trustedTunnels: dataReady && packetReady && providersAgree ? currentTunnels : [])
        }
    }
}
