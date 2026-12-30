public struct ApplicationSelection: Sendable, Hashable {
    public let applications: [ApplicationIdentity]

    public init(_ applications: [ApplicationIdentity]) {
        var seenPaths: Set<String> = []
        self.applications = applications.filter { application in seenPaths.insert(application.path).inserted }
    }

    public func conflicts(with other: ApplicationSelection) -> Bool {
        let identifiers = Set(applications.flatMap(\.signingIdentifiers))
        return other.applications.contains { candidate in
            !identifiers.isDisjoint(with: candidate.signingIdentifiers)
                || applications.contains { application in
                    application.path == candidate.path || application.path.hasPrefix(candidate.path + "/")
                        || candidate.path.hasPrefix(application.path + "/")
                }
        }
    }

    public var isEmpty: Bool {
        applications.isEmpty
    }
}
