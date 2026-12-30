import TunnelConfiguration
import TunnelLibrary

struct ImportCandidateEvaluator {
    private let existingTunnels: [Tunnel]
    private let fallbackNames: ImportFallbackNames
    private var takenNames: [TunnelName]

    init(library: TunnelLibrarySnapshot, fallbackNames: ImportFallbackNames) {
        existingTunnels = library.tunnels
        takenNames = library.tunnels.map(\.name) + library.unreadableRecords.map(\.name)
        self.fallbackNames = fallbackNames
    }

    mutating func evaluate(_ extracted: ExtractedConfiguration) -> ImportPreviewCandidate {
        let result = TunnelProfile.parse(extracted.text)
        let proposedName = proposedName(for: extracted, profile: result.profile)
        let uniqueName = UniqueTunnelNameResolver.uniqueName(for: proposedName, takenNames: takenNames)
        let pendingLogin = result.loginEndpoint != nil
        if result.profile != nil || pendingLogin {
            takenNames.append(uniqueName)
        }
        return ImportPreviewCandidate(
            source: extracted.source,
            proposedName: proposedName,
            uniqueName: uniqueName,
            profile: result.profile,
            endpoint: result.profile?.endpoint ?? result.loginEndpoint,
            pendingLogin: pendingLogin ? PendingOpenVPNLogin(text: extracted.text) : nil,
            issues: result.issues.filter { $0.kind != .missingOpenVPNLogin },
            alreadyImportedAs: existingTunnels.first { $0.profile == result.profile }?.name
        )
    }

    private func proposedName(for extracted: ExtractedConfiguration, profile: TunnelProfile?) -> TunnelName {
        if let name = extracted.fileName.flatMap(TunnelName.derived(fromFileName:)) {
            return name
        }
        if case .outline(let key) = profile, let label = key.label, let name = try? TunnelName(label) {
            return name
        }
        return fallbackNames.name(for: extracted.source)
    }
}
