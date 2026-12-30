import Foundation

public struct ExportTunnelsUseCase: Sendable {
    private let persistence: TunnelPersistence
    private let archiveWriter: any ArchiveWriter

    public init(records: any TunnelRecordRepository, secrets: any TunnelSecretStore, archiveWriter: any ArchiveWriter) {
        persistence = TunnelPersistence(records: records, secrets: secrets)
        self.archiveWriter = archiveWriter
    }

    public func exportConfiguration(of id: TunnelIdentifier) async throws(TunnelLibraryError)
        -> ExportedConfigurationFile
    {
        let records = try await persistence.records.loadRecords()
        let record = records[try TunnelRecordAccess.index(of: id, in: records)]
        let tunnel = try await persistence.tunnel(for: record)
        return ExportedConfigurationFile(
            fileName: ExportFileNaming.fileName(for: tunnel), contents: tunnel.profile.text)
    }

    public func exportAll() async throws(TunnelLibraryError) -> ExportedArchive {
        var readableTunnels: [Tunnel] = []
        var skippedTunnels: [TunnelName] = []
        for record in try await persistence.records.loadRecords() {
            do {
                readableTunnels.append(try await persistence.tunnel(for: record))
            } catch .unreadableConfiguration, .storage(.missingConfiguration), .storage(.corruptedData) {
                skippedTunnels.append(record.name)
            }
        }
        let fileNames = ExportFileNaming.uniqueFileNames(for: readableTunnels)
        let files = zip(readableTunnels, fileNames).map { tunnel, fileName in
            ExportedConfigurationFile(fileName: fileName, contents: tunnel.profile.text)
        }
        do {
            return ExportedArchive(contents: try archiveWriter.archive(files), skippedTunnels: skippedTunnels)
        } catch {
            throw .archiveFailed
        }
    }
}
