import ProviderMessaging
import TunnelEngine
import TunnelLibrary

public actor ProfileGroupMessenger: ProviderMessenger {
    public private(set) var requests: [ProviderRequest] = []
    private var profiles: [TunnelProviderConfiguration]
    private var rejection: ProviderFailure?
    private var dropsNextReply = false

    public init(profiles: [TunnelProviderConfiguration]) {
        self.profiles = profiles
    }

    public func rejectMutations(_ reason: ProviderFailure) {
        rejection = reason
    }

    public func dropNextMutationReply() {
        dropsNextReply = true
    }

    public func send(_ request: ProviderRequest) async throws(ProviderMessagingError) -> ProviderResponse {
        requests.append(request)
        switch request {
        case .activeProfiles:
            return .profiles(profiles)
        case .profileStatistics(let id):
            return statistics(for: id)
        case .addProfile(let profile), .updateProfile(let profile):
            if let rejection { return .failure(reason: rejection) }
            profiles.removeAll { $0.tunnelID == profile.tunnelID }
            profiles.append(profile)
        case .removeProfile(let id):
            if let rejection { return .failure(reason: rejection) }
            profiles.removeAll { $0.tunnelID == id }
        default:
            return .failure(reason: .malformedRequest)
        }
        if dropsNextReply {
            dropsNextReply = false
            throw .noResponse
        }
        return .profiles(profiles)
    }

    private func statistics(for id: TunnelIdentifier) -> ProviderResponse {
        guard profiles.contains(where: { $0.tunnelID == id }) else { return .failure(reason: .tunnelNotRunning) }
        return .runtimeStatistics(statistics: RuntimeStatistics(receivedByteCount: 31, transmittedByteCount: 11))
    }
}
