import DesignSystemPresentation
import SwiftUI

struct TrafficRows: View {
    let received: UInt64
    let sent: UInt64

    var body: some View {
        KeyValueRow(Text("Received", bundle: .module), value: Self.byteCount(received))
        KeyValueRow(Text("Sent", bundle: .module), value: Self.byteCount(sent))
    }

    private static func byteCount(_ count: UInt64) -> Text {
        Text(Int64(clamping: count), format: .byteCount(style: .file))
    }
}
