import TunnelConfiguration

public protocol ProfileEngine: Sendable {
    func prepare(_ profile: TunnelProfile) async throws(TunnelEngineError) -> any PreparedProfile
}
