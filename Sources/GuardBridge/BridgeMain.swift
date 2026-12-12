import Foundation
#if SWIFT_PACKAGE
import GuardCore
#endif

@main enum BridgeMain {
    static func readExactly(_ count: Int) -> Data? {
        var result = Data()
        while result.count < count {
            guard let chunk = try? FileHandle.standardInput.read(upToCount: count - result.count), !chunk.isEmpty else { return nil }
            result.append(chunk)
        }
        return result
    }

    static func reply(allowed: Bool, reason: String) -> Never {
        let payload: [String: Any] = ["allowed": allowed, "reason": reason, "protocolVersion": 1]
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        var size = UInt32(data.count).littleEndian
        FileHandle.standardOutput.write(withUnsafeBytes(of: &size) { Data($0) } + data)
        exit(0)
    }

    static func main() {
        guard let header = readExactly(4) else { exit(1) }
        let size = header.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << ($1.offset * 8) }
        guard size > 0, size <= 65_536, let data = readExactly(Int(size)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["command"] as? String == "status" else { reply(allowed: false, reason: "invalid-request") }
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let infoURL = executable.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let service = info["GuardMachServiceName"] as? String, !service.contains("$(") else {
            reply(allowed: false, reason: "setup")
        }
        let connection = NSXPCConnection(machServiceName: service, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: GuardStatusProtocol.self)
        connection.resume()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { reply(allowed: false, reason: "unavailable") }
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in reply(allowed: false, reason: "unavailable") } as? GuardStatusProtocol
        guard let proxy else { reply(allowed: false, reason: "unavailable") }
        proxy.readHealth { data in
            guard let health = try? JSONDecoder().decode(ProviderHealth.self, from: data) else {
                reply(allowed: false, reason: "unavailable")
            }
            reply(allowed: health.ready, reason: health.ready ? "ready" : "blocked")
        }
        withExtendedLifetime(connection) { dispatchMain() }
    }
}
