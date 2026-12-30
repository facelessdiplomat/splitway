import Foundation
import ProviderMessaging

public protocol ProxyProfileStore: Sendable {
    func load(for activationID: UUID) async throws(ProxyProfileStoreError) -> [TunnelProviderConfiguration]?
    func save(_ configurations: [TunnelProviderConfiguration], for activationID: UUID)
        async throws(ProxyProfileStoreError)
}
