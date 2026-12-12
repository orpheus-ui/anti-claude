import Foundation
import NetworkExtension
import Network
#if SWIFT_PACKAGE
import GuardCore
#endif

final class PacketProvider: NEFilterPacketProvider {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        let runtime = GuardRuntime.shared
        runtime.setPacketReady(false)
        runtime.configurePacket(.decode(filterConfiguration.vendorConfiguration))
        packetHandler = { _, interface, _, pointer, length in
            let bytes = UnsafeRawBufferPointer(start: pointer, count: length)
            let name = String(cString: nw_interface_get_name(interface))
            let index = nw_interface_get_index(interface)
            return runtime.shouldDrop(bytes, interfaceName: name, interfaceIndex: index) ? .drop : .allow
        }
        runtime.setPacketReady(true)
        completionHandler(nil)
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        GuardRuntime.shared.setPacketReady(false)
        packetHandler = nil
        completionHandler()
    }
}
