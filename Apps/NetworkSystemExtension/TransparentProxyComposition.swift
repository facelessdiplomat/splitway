import Diagnostics
import DiagnosticsInfrastructure
import Foundation
import PacketTunnel
import PacketTunnelInfrastructure
import ProviderMessaging
import SecretDeliveryInfrastructure
import SharedKernel
import TransparentProxy
import TransparentProxyInfrastructure
import TunnelCoreAdapter

struct TransparentProxyComposition: Sendable {
    private static let fallbackSubsystem = "Splitway.TransparentProxy"
    private static let maintenanceInterval = Duration.seconds(5)

    let group: TransparentProxyGroup
    let handler: TransparentProxyMessageHandler
    let messageDispatcher: ProviderMessageDispatcher<TransparentProxyMessageHandler>
    let log: LogRecorder

    init(bundle: Bundle = .main) {
        log = LogRecorder(
            source: .tunnelExtension,
            store: RotatingFileLogStore(directory: PacketTunnelComposition.logDirectory(in: bundle)),
            systemLog: OSLogWriter(subsystem: bundle.bundleIdentifier ?? Self.fallbackSubsystem, category: "Proxy")
        )
        let resolver = SourceApplicationResolver(
            reader: SecurityCodeIdentityReader(), ancestry: KernelProcessAncestryReader())
        let attribution = SuspiciousAttributionMonitor(log: SuspiciousAttributionLogRecorder(log: log))
        group = TransparentProxyGroup {
            Self.session(resolver: resolver, attribution: attribution)
        }
        handler = TransparentProxyMessageHandler(
            group: group,
            loadActiveTunnel: LoadActiveTunnelUseCase(secrets: SystemKeychainSecretStore()),
            store: FileProxyProfileStore()
        )
        messageDispatcher = ProviderMessageDispatcher(handler: handler)
    }

    private static func session(
        resolver: SourceApplicationResolver, attribution: SuspiciousAttributionMonitor
    ) -> TransparentProxySession {
        TransparentProxySession(
            starter: TransparentProxyStarter(
                engine: TunnelCoreUserspaceNetworkEngine(),
                endpointResolution: ResolveTunnelEndpointsUseCase(resolver: SystemEndpointResolver()),
                pathMTU: PrimaryInterfaceMTUReader(), profileEngine: TunnelCoreProfileEngine()
            ),
            router: ProxiedFlowRouter(
                sourceResolver: resolver,
                attribution: attribution,
                environment: RelayEnvironment(
                    targetQueue: DispatchQueue(
                        label: "Splitway.ProxyRelays", qos: .userInitiated, attributes: .concurrent),
                    clock: SystemWallClock()
                )
            ),
            pathMonitor: NetworkPathObserver(),
            ticker: RepeatingTicker(interval: Self.maintenanceInterval),
            clock: SystemWallClock()
        )
    }
}
