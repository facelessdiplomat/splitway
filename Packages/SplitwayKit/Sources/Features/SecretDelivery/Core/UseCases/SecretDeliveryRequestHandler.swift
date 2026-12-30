import Foundation
import TunnelLibrary

public struct SecretDeliveryRequestHandler: Sendable {
    private let store: any ErasableTunnelSecretStore
    private let eraseExtensionData: @Sendable () async throws -> Void

    public init(
        store: any ErasableTunnelSecretStore,
        eraseExtensionData: @escaping @Sendable () async throws -> Void = {}
    ) {
        self.store = store
        self.eraseExtensionData = eraseExtensionData
    }

    public func reply(to request: Data) async -> Data {
        SecretDeliveryCodec.data(for: await outcome(of: request))
    }

    private func outcome(of request: Data) async -> SecretDeliveryReply {
        let message: SecretDeliveryMessage
        do {
            message = try SecretDeliveryCodec.message(from: request)
        } catch {
            return .failed(error == .unsupportedSchemaVersion ? .unsupportedSchemaVersion : .malformedMessage)
        }
        do {
            switch message {
            case .store(let tunnel, let configurationText):
                try await store.saveConfigurationText(configurationText, for: tunnel)
            case .remove(let tunnel):
                try await store.deleteConfigurationText(for: tunnel)
            case .removeAll:
                async let secrets: Void = store.deleteAllConfigurationTexts()
                async let metadata: Void = eraseExtensionData()
                _ = try await (secrets, metadata)
            }
            return .done
        } catch {
            return .failed(.storageUnavailable)
        }
    }
}
