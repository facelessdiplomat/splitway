import AppRouting
import Foundation
import ProviderMessaging
import Testing
import TransparentProxy
import TransparentProxyInfrastructure
import TunnelLibrary

@Suite
struct FileProxyProfileStoreTests {
    @Test
    func keepsOnlyTheLatestActivationAndDistinguishesAnEmptyGroupFromAFreshOne() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileProxyProfileStore(directory: directory)
        let first = UUID()
        let second = UUID()
        let configuration = TunnelProviderConfiguration(
            tunnelID: TunnelIdentifier(),
            routingPolicy: RoutingPolicy(mode: .selectedApplications(ApplicationSelection([]))))
        #expect(try await store.load(for: first) == nil)
        try await store.save([configuration], for: first)
        let unrelated = directory.appending(path: UUID().uuidString + ".json")
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: false)
        let reopened = FileProxyProfileStore(directory: directory)
        #expect(try await reopened.load(for: first) == [configuration])
        #expect(try await reopened.load(for: second) == nil)
        try await reopened.save([], for: second)
        #expect(try await reopened.load(for: second) == [])
        #expect(try await reopened.load(for: first) == nil)
        #expect(FileManager.default.fileExists(atPath: unrelated.path()))
    }

    @Test
    func uninstallErasesCurrentAndStaleSnapshotsOnly() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileProxyProfileStore(directory: directory)
        try await store.removeAll()
        let activation = UUID()
        try await store.save([], for: activation)
        let stale = directory.appending(path: UUID().uuidString + ".json")
        let unrelated = directory.appending(path: "unrelated.json")
        try Data("stale".utf8).write(to: stale)
        try Data("other".utf8).write(to: unrelated)

        try await store.removeAll()
        try await store.removeAll()

        #expect(try await store.load(for: activation) == nil)
        #expect(!FileManager.default.fileExists(atPath: stale.path()))
        #expect(try Data(contentsOf: unrelated) == Data("other".utf8))
    }

    @Test
    func refusesCorruptedStateWithoutResurrectingTheOriginalSlot() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileProxyProfileStore(directory: directory)
        let activation = UUID()
        try await store.save([], for: activation)
        let file = try #require(
            FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        try Data("invalid".utf8).write(to: file)

        await #expect(throws: ProxyProfileStoreError.unavailable) {
            try await store.load(for: activation)
        }
        #expect(try await store.load(for: UUID()) == nil)
    }
}
