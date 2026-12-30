import TunnelLibrary

public enum TunnelImportAlert: Sendable, Equatable {
    case emptyClipboard
    case invalidOutlineClipboard
    case library(TunnelLibraryError)
}
