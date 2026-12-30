import Foundation
import ProviderMessaging
import TransparentProxy

public actor FileProxyProfileStore: ProxyProfileStore {
    private struct Snapshot: Codable {
        let version: Int
        let profiles: [TunnelProviderConfiguration]
    }

    private static let version = 1
    private let directory: URL
    private nonisolated let queue = DispatchSerialQueue(label: "Splitway.ActiveProfiles")

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    public init(directory: URL = URL.applicationSupportDirectory.appending(path: "Splitway/ActiveProfiles")) {
        self.directory = directory
    }

    public func load(for activationID: UUID) async throws(ProxyProfileStoreError) -> [TunnelProviderConfiguration]? {
        do {
            let bytes = try Data(contentsOf: file(for: activationID))
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: bytes)
            guard snapshot.version == Self.version else { throw ProxyProfileStoreError.unavailable }
            return snapshot.profiles
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw .unavailable
        }
    }

    public func save(
        _ configurations: [TunnelProviderConfiguration],
        for activationID: UUID
    ) async throws(ProxyProfileStoreError) {
        let snapshot = Snapshot(version: Self.version, profiles: configurations)
        let destination = file(for: activationID)
        do {
            let bytes = try JSONEncoder().encode(snapshot)
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try bytes.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            throw .unavailable
        }
        try? removeActivations(except: destination.lastPathComponent)
    }

    public func removeAll() throws(ProxyProfileStoreError) {
        try removeActivations(except: nil)
    }

    private func file(for activationID: UUID) -> URL {
        directory.appending(path: activationID.uuidString + ".json")
    }

    private func removeActivations(except current: String?) throws(ProxyProfileStoreError) {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            throw .unavailable
        }
        var hasFailure = false
        for file in files where file.lastPathComponent != current && file.pathExtension == "json" {
            guard UUID(uuidString: file.deletingPathExtension().lastPathComponent) != nil else { continue }
            do {
                guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
                try FileManager.default.removeItem(at: file)
            } catch {
                hasFailure = true
            }
        }
        if hasFailure { throw .unavailable }
    }
}
