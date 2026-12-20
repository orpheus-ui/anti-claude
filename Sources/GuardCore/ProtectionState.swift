import Foundation

public enum ProtectionState: Sendable {
    case off, settingUp, checking, needsAttention, blocked, ready

    public func allowsDesktopLaunch(hasVerifiedVPN: Bool) -> Bool {
        self == .ready && hasVerifiedVPN
    }

    public static func resolve(isEnabled: Bool, isSettingUp: Bool,
                               isInitialCheck: Bool, health: ProviderHealth?, healthIsFresh: Bool,
                               configurationMatches: Bool) -> ProtectionState {
        if isSettingUp { return .settingUp }
        if !isEnabled { return .off }
        if isInitialCheck && health == nil { return .checking }
        guard let health, healthIsFresh, configurationMatches, health.dataReady, health.packetReady,
              !health.saturated, health.vpnDetection.isAvailable else { return .needsAttention }
        if !health.tunnelAvailable { return .blocked }
        return health.ready ? .ready : .needsAttention
    }
}
