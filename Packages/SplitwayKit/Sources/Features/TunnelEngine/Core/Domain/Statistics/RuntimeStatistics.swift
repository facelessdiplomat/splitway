import Foundation

public struct RuntimeStatistics: Sendable, Hashable, Codable {
    public let peers: [PeerRuntimeStatistics]

    private let received: UInt64?
    private let transmitted: UInt64?

    public init(receivedByteCount: UInt64, transmittedByteCount: UInt64) {
        peers = []
        received = receivedByteCount
        transmitted = transmittedByteCount
    }

    public init(peers: [PeerRuntimeStatistics]) {
        self.peers = peers
        received = nil
        transmitted = nil
    }

    public var receivedByteCount: UInt64 {
        received ?? peers.reduce(0) { total, peer in total + peer.receivedByteCount }
    }

    public var transmittedByteCount: UInt64 {
        transmitted ?? peers.reduce(0) { total, peer in total + peer.transmittedByteCount }
    }

    public var latestHandshake: Date? {
        peers.compactMap(\.latestHandshake).max()
    }
}
