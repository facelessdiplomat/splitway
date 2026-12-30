import AppRouting
import AppRoutingTestSupport
import Testing

@Suite
struct ApplicationAssignmentTests {
    @Test
    func ranksExplicitMatchesBeforeTheNearestLauncher() throws {
        let matcher = try ApplicationMatcher(FlowRoutingFixtures.snapshot().applications)
        let browser = FlowRoutingFixtures.browser
        let mail = FlowRoutingFixtures.otherApplication
        let shell = FlowRoutingFixtures.appleShell
        #expect(matcher.matchDepth(of: browser.launched(by: [mail])) == 0)
        #expect(matcher.matchDepth(of: shell.launched(by: [mail, browser])) == 2)
        #expect(matcher.matchDepth(of: FlowRoutingFixtures.exitedBrowser) == 0)
        #expect(matcher.matchDepth(of: FlowRoutingFixtures.spoofedBrowser) == nil)
    }

    @Test
    func rejectsAmbiguousPathsAndSharedSigningIdentifiersAcrossProfiles() throws {
        let selected = try ApplicationSelection(FlowRoutingFixtures.snapshot().applications)
        let inner = try Self.selection(path: "/Applications/Browser.app/Contents/MacOS/Browser")
        let moved = try Self.selection(path: "/bin/alternate", identifier: "com.example.browser.helper")
        let neighbour = try Self.selection(path: "/Applications/Browser.app Tools")
        #expect(selected.conflicts(with: inner))
        #expect(inner.conflicts(with: selected))
        #expect(moved.conflicts(with: selected))
        #expect(!selected.conflicts(with: neighbour))
        #expect(!selected.conflicts(with: ApplicationSelection([])))
    }

    private static func selection(path: String, identifier: String? = nil) throws -> ApplicationSelection {
        ApplicationSelection([
            try ApplicationIdentity(
                kind: .commandLineTool, displayName: "Tool", path: path,
                signingIdentifiers: identifier.map { [$0] } ?? [])
        ])
    }
}
