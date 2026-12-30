import AppRouting
import SwiftUI

extension RoutingModeKind {
    public var title: Text {
        switch self {
        case .allTraffic:
            #if os(macOS)
                Text("Primary VPN", bundle: .module)
            #else
                Text("All traffic", bundle: .module)
            #endif
        case .selectedApplications: Text("Selected apps", bundle: .module)
        case .selectedServices: Text("Selected services", bundle: .module)
        }
    }

    #if os(macOS)
        public var routingExplanation: Text? {
            switch self {
            case .allTraffic:
                Text(
                    """
                    This VPN replaces the current primary VPN and handles all traffic covered by its routes. \
                    VPNs for selected apps take priority.
                    """,
                    bundle: .module)
            case .selectedApplications:
                Text(
                    """
                    Selected apps use this VPN before the primary VPN. Each app can use one active profile. \
                    Unassigned apps use the primary VPN or connect directly if it’s off.
                    """,
                    bundle: .module)
            case .selectedServices:
                nil
            }
        }
    #endif
}
