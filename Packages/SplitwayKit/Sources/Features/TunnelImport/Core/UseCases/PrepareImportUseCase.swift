import TunnelConfiguration
import TunnelLibrary

public struct PrepareImportUseCase: Sendable {
    private let loadTunnels: LoadTunnelsUseCase
    private let extractor: ImportPayloadExtractor
    private let fallbackNames: ImportFallbackNames

    public init(
        records: any TunnelRecordRepository,
        secrets: any TunnelSecretStore,
        archiveReader: any ArchiveReader,
        fallbackNames: ImportFallbackNames
    ) {
        loadTunnels = LoadTunnelsUseCase(records: records, secrets: secrets)
        extractor = ImportPayloadExtractor(archiveReader: archiveReader)
        self.fallbackNames = fallbackNames
    }

    public func execute(
        _ payloads: [ImportPayload],
        unreadableFileNames: [String] = [],
        format: ImportFileFormat? = nil
    ) async throws(TunnelLibraryError) -> ImportPreview {
        try await prepare(extractor.extract(payloads), unreadableFileNames: unreadableFileNames, format: format)
    }

    #if os(macOS)
        public func outlineKey(_ text: String) async throws(TunnelLibraryError) -> ImportPreview? {
            let extraction = extractor.extract([.text(text)])
            guard case .outline = extraction.configurations.first?.result.profile else { return nil }
            return try await prepare(extraction)
        }
    #endif

    private func prepare(
        _ extraction: ImportPayloadExtraction,
        unreadableFileNames: [String] = [],
        format: ImportFileFormat? = nil
    ) async throws(TunnelLibraryError) -> ImportPreview {
        let library = try await loadTunnels.execute()
        var evaluator = ImportCandidateEvaluator(library: library, fallbackNames: fallbackNames)
        var failures = unreadableFileNames.map { fileName in
            ImportSourceFailure(source: .file(name: fileName), reason: .unreadable)
        }
        failures += extraction.failures
        var candidates: [ImportPreviewCandidate] = []
        for configuration in extraction.configurations {
            if let format, !format.accepts(configuration.result) {
                failures.append(ImportSourceFailure(source: configuration.source, reason: .wrongFormat(format)))
            } else {
                candidates.append(evaluator.evaluate(configuration))
            }
        }
        return ImportPreview(candidates: candidates, failures: failures, existingNames: library.entries.map(\.name))
    }
}
