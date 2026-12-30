import TunnelConfiguration
import TunnelLibrary

public struct ImportSelection: Sendable, Equatable {
    public let preview: ImportPreview
    private var selectedIndices: Set<Int>
    private var authenticatedProfiles: [Int: TunnelProfile] = [:]
    private var chosenNames: [Int: TunnelName] = [:]

    public init(preview: ImportPreview) {
        self.preview = preview
        selectedIndices = Set(
            preview.candidates.indices.filter { index in
                preview.candidates[index].isImportable && preview.candidates[index].alreadyImportedAs == nil
            }
        )
    }

    public var hasSelection: Bool {
        !selectedIndices.isEmpty
    }

    public var isReady: Bool {
        hasSelection && selectedIndices.allSatisfy { profile(at: $0) != nil }
    }

    public mutating func setCredentials(username: String, password: String, at index: Int) {
        guard preview.candidates.indices.contains(index), let login = preview.candidates[index].pendingLogin else {
            return
        }
        authenticatedProfiles[index] = login.profile(username: username, password: password)
    }

    private func profile(at index: Int) -> TunnelProfile? {
        preview.candidates[index].profile ?? authenticatedProfiles[index]
    }

    public var importNames: [Int: TunnelName] {
        var takenNames = preview.existingNames
        var names: [Int: TunnelName] = [:]
        for index in preview.candidates.indices where selectedIndices.contains(index) {
            let name = UniqueTunnelNameResolver.uniqueName(for: chosenName(of: index), takenNames: takenNames)
            takenNames.append(name)
            names[index] = name
        }
        return names
    }

    public var candidatesToImport: [ImportCandidate] {
        guard isReady else { return [] }
        let names = importNames
        return preview.candidates.indices.compactMap { index in
            guard let name = names[index], let profile = profile(at: index) else {
                return nil
            }
            return ImportCandidate(proposedName: name, profile: profile)
        }
    }

    public func isSelected(_ index: Int) -> Bool {
        selectedIndices.contains(index)
    }

    public func chosenName(of index: Int) -> TunnelName {
        chosenNames[index] ?? preview.candidates[index].proposedName
    }

    public mutating func setSelected(_ isSelected: Bool, at index: Int) {
        guard preview.candidates.indices.contains(index), preview.candidates[index].isImportable else { return }
        if isSelected {
            selectedIndices.insert(index)
        } else {
            selectedIndices.remove(index)
        }
    }

    public mutating func rename(at index: Int, to name: TunnelName) {
        chosenNames[index] = name
    }
}
