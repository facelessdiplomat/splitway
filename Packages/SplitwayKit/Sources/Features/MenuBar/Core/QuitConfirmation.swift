public protocol QuitConfirmation: Sendable {
    @MainActor
    func decision(forActiveTunnelsNamed names: [String]) async -> QuitDecision
}
