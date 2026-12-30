import Foundation
import Testing
import TunnelEngine

@Suite
struct ProfileStatisticsTests {
    @Test
    func transfersCountersWithoutWireGuardPeersOrAHandshakeWarning() throws {
        let original = RuntimeStatistics(receivedByteCount: 189, transmittedByteCount: 50_008)
        let result = try JSONDecoder().decode(RuntimeStatistics.self, from: JSONEncoder().encode(original))
        #expect(result.receivedByteCount == 189)
        #expect(result.transmittedByteCount == 50_008)
        #expect(result.peers.isEmpty)
        #expect(!result.hasUnansweredFirstHandshake)
    }
}
