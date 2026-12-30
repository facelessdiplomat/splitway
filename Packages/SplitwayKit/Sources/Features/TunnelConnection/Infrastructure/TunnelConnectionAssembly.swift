import ProviderMessaging
import TunnelConnection

public struct TunnelConnectionAssembly: Sendable {
    private let providerBundleIdentifier: String
    private let controller: any SystemTunnelController
    private let coordinator: ConnectionCoordinator
    private let applications: ApplicationConnections?
    private let messenger: any ProviderMessenger

    public init(
        providerBundleIdentifier: String,
        wrappingController wrap: (any SystemTunnelController) -> any SystemTunnelController = { controller in
            controller
        }
    ) {
        self.providerBundleIdentifier = providerBundleIdentifier
        controller = wrap(ProviderSlotController<PacketTunnelSlot>(providerBundleIdentifier: providerBundleIdentifier))
        messenger = ProviderSlotMessenger<PacketTunnelSlot>(providerBundleIdentifier: providerBundleIdentifier)
        #if os(macOS)
            let proxy = ProviderSlotController<TransparentProxySlot>(
                providerBundleIdentifier: providerBundleIdentifier)
            applications = ApplicationConnections(
                controller: wrap(proxy),
                messenger: ProviderSlotMessenger<TransparentProxySlot>(
                    providerBundleIdentifier: providerBundleIdentifier))
        #else
            applications = nil
        #endif
        coordinator = ConnectionCoordinator(controller: controller, applications: applications)
    }

    public var activateTunnel: ActivateTunnelUseCase {
        ActivateTunnelUseCase(coordinator: coordinator)
    }

    public var deactivateTunnel: DeactivateTunnelUseCase {
        DeactivateTunnelUseCase(coordinator: coordinator)
    }

    public var applyRoutingPolicy: ApplyRoutingPolicyUseCase {
        ApplyRoutingPolicyUseCase(messenger: messenger, applications: applications)
    }

    public var observeConnection: ObserveConnectionStateUseCase {
        ObserveConnectionStateUseCase(controller: controller, applications: applications)
    }

    public var readSlotState: ReadSlotStateUseCase {
        ReadSlotStateUseCase(controller: controller, applications: applications)
    }

    public var fetchStatistics: FetchRuntimeStatisticsUseCase {
        FetchRuntimeStatisticsUseCase(messenger: messenger, primary: controller, applications: applications)
    }

    public var activityProbe: ConnectionActivityProbe {
        ConnectionActivityProbe(controller: controller, coordinator: coordinator)
    }

    public func removeSystemConfigurations() async throws(ConnectionFailure) {
        var failure: ConnectionFailure?
        do {
            try await ProviderSlotRemoval<PacketTunnelSlot>(providerBundleIdentifier: providerBundleIdentifier)
                .removeConfigurations()
        } catch {
            failure = error
        }
        #if os(macOS)
            do {
                try await ProviderSlotRemoval<TransparentProxySlot>(providerBundleIdentifier: providerBundleIdentifier)
                    .removeConfigurations()
            } catch {
                failure = error
            }
        #endif
        if let failure {
            throw failure
        }
    }
}
