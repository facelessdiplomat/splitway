public enum ImportSourceFailureReason: Sendable, Equatable {
    case unreadable
    case notText
    case wrongFormat(ImportFileFormat)
    case archiveRejected(ArchiveReadingError)
    case noConfigurationsInArchive
}
