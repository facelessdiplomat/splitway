import TunnelConnection
import TunnelLibrary

public enum TunnelEditorFailure: Error, Sendable, Equatable {
    case applicationConflict
    case validationUnavailable
    case routingRestoreFailed
    case saving(TunnelLibraryError)
    case restarting(ConnectionFailure)
}
