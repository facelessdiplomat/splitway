import Foundation
import ProviderMessaging
import TransparentProxy

actor MemoryProxyProfileStore: ProxyProfileStore {
    private var saved: [UUID: [TunnelProviderConfiguration]] = [:]
    private var canSave = true
    private var pause: (@Sendable () async -> Void)?

    func delayNextSave(_ operation: @escaping @Sendable () async -> Void) {
        pause = operation
    }

    func failSaves() {
        canSave = false
    }

    func load(for activationID: UUID) async throws(ProxyProfileStoreError) -> [TunnelProviderConfiguration]? {
        saved[activationID]
    }

    func save(_ configurations: [TunnelProviderConfiguration], for activationID: UUID)
        async throws(ProxyProfileStoreError)
    {
        if let pause {
            self.pause = nil
            await pause()
        }
        guard canSave else { throw .unavailable }
        saved[activationID] = configurations
    }
}
