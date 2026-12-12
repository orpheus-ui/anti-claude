import Foundation
import NetworkExtension
#if SWIFT_PACKAGE
import GuardCore
#endif

final class StatusService: NSObject, GuardStatusProtocol {
    func readHealth(reply: @escaping (Data) -> Void) {
        reply((try? JSONEncoder().encode(GuardRuntime.shared.health())) ?? Data())
    }
}

final class StatusListener: NSObject, NSXPCListenerDelegate {
    private let service = StatusService()
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // This interface is read-only and contains aggregate readiness, no traffic data.
        connection.exportedInterface = NSXPCInterface(with: GuardStatusProtocol.self)
        connection.exportedObject = service
        connection.resume()
        return true
    }
}

@main enum ExtensionMain {
    static func main() {
        autoreleasepool {
            let delegate = StatusListener()
            let network = Bundle.main.object(forInfoDictionaryKey: "NetworkExtension") as? [String: Any]
            guard let name = network?["NEMachServiceName"] as? String else { fatalError("Missing Mach service name") }
            let listener = NSXPCListener(machServiceName: name)
            listener.delegate = delegate
            listener.resume()
            NEProvider.startSystemExtensionMode()
            withExtendedLifetime((listener, delegate)) { dispatchMain() }
        }
    }
}
