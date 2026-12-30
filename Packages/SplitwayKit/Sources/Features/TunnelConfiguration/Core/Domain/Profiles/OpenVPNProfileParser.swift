import Foundation

struct OpenVPNProfileParser {
    private static let controlKeys: Set<String> = ["tls-auth", "tls-crypt", "tls-crypt-v2"]
    private static let inlineBlocks = controlKeys.union(["ca", "cert", "key", "auth-user-pass"])

    private let text: String
    private let lines: [Substring]
    private var endpoint: Endpoint?
    private var blocks: Set<String> = []
    private var login: ClosedRange<Int>?
    private var issues: [ConfigurationIssue] = []

    static func recognizes(_ text: String) -> Bool {
        for line in text.split(whereSeparator: \.isNewline) {
            let content = line.drop(while: \.isWhitespace)
            if content.first == "[" { return false }
            let token = content.prefix { !$0.isWhitespace }
            if ["client", "tls-client", "dev", "remote", "<ca>", "<auth-user-pass>"].contains(token) {
                return true
            }
        }
        return false
    }

    init(_ text: String) {
        self.text = text.hasPrefix("\u{feff}") ? String(text.dropFirst()) : text
        lines = self.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        parseLines()
    }

    var result: TunnelProfileParsingResult {
        guard !issues.contains(where: { $0.severity == .error }) else {
            return TunnelProfileParsingResult(profile: nil, issues: issues)
        }
        guard let endpoint, blocks.contains("ca"), blocks.intersection(Self.controlKeys).count == 1,
            blocks.contains("cert") == blocks.contains("key")
        else { return .failure(.invalidOpenVPNProfile) }
        if let login, login.lowerBound == login.upperBound {
            let missingLogin = ConfigurationIssue(line: login.lowerBound + 1, kind: .missingOpenVPNLogin)
            return TunnelProfileParsingResult(profile: nil, issues: issues + [missingLogin], loginEndpoint: endpoint)
        }
        let profile = OpenVPNProfile(text: text, endpoint: endpoint, hasCredentials: login != nil)
        return TunnelProfileParsingResult(profile: .openVPN(profile), issues: issues)
    }

    var requiresCredentials: Bool {
        result.issues.contains { $0.kind == .missingOpenVPNLogin }
    }

    func replacingCredentials(username: String, password: String) -> String? {
        guard let login, Self.validCredential(username), Self.validCredential(password) else { return nil }
        let inlineLogin = "<auth-user-pass>\n\(username)\n\(password)\n</auth-user-pass>"
        var edited = lines.map(String.init)
        edited.replaceSubrange(login, with: [inlineLogin])
        let updated = edited.joined(separator: "\n")
        guard case .openVPN = TunnelProfile.parse(updated).profile else { return nil }
        return updated
    }

    private static func validCredential(_ credential: String) -> Bool {
        !credential.isEmpty && !credential.lowercased().contains("<auth-user-pass>")
            && !credential.lowercased().contains("</auth-user-pass>")
            && !credential.contains(where: \.isNewline)
            && !credential.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    private mutating func parseLines() {
        guard !text.contains("\0"), !text.contains(where: { $0.isNewline && $0 != "\n" && $0 != "\r\n" }) else {
            issues.append(ConfigurationIssue(line: nil, kind: .invalidOpenVPNProfile))
            return
        }
        var index = 0
        while index < lines.count {
            let content = lines[index].prefix { $0 != "#" && $0 != ";" }.trimmingCharacters(in: .whitespaces)
            let start = index
            defer { index += 1 }
            if content.isEmpty { continue }
            if content.hasPrefix("<") {
                guard consumeInlineBlock(content, at: &index) else {
                    issues.append(ConfigurationIssue(line: start + 1, kind: .invalidOpenVPNProfile))
                    return
                }
            } else if !consumeDirective(content, at: index) {
                issues.append(ConfigurationIssue(line: start + 1, kind: .unsupportedOpenVPNDirective))
                return
            }
        }
    }

    private mutating func consumeInlineBlock(_ tag: String, at index: inout Int) -> Bool {
        let name = String(tag.dropFirst().dropLast())
        guard tag.hasSuffix(">"), Self.inlineBlocks.contains(name),
            name == "ca" || !blocks.contains(name),
            let end = lines[(index + 1)...].firstIndex(where: {
                $0.trimmingCharacters(in: .whitespaces) == "</\(name)>"
            })
        else { return false }
        let body = lines[(index + 1)..<end]
        guard body.contains(where: { !$0.allSatisfy(\.isWhitespace) }) else { return false }
        if name == "key" && body.contains(where: Self.indicatesEncryptedKey) { return false }
        if name == "auth-user-pass" {
            guard lines[index].trimmingCharacters(in: .whitespaces) == tag, login == nil,
                body.count == 2, body.allSatisfy({ Self.validCredential(String($0)) })
            else {
                return false
            }
            login = index...end
        } else if body.contains(where: { $0.contains("<auth-user-pass>") || $0.contains("</auth-user-pass>") }) {
            return false
        }
        blocks.insert(name)
        index = end
        return true
    }

    private static func indicatesEncryptedKey(_ line: Substring) -> Bool {
        line.contains("BEGIN ENCRYPTED PRIVATE KEY") || (line.hasPrefix("Proc-Type:") && line.contains("ENCRYPTED"))
    }

    private mutating func consumeDirective(_ content: String, at index: Int) -> Bool {
        let tokens = content.split { $0 == " " || $0 == "\t" }.map(String.init)
        guard let directive = tokens.first else { return false }
        let arguments = Array(tokens.dropFirst())
        switch directive {
        case "remote":
            guard let remote = OpenVPNDirective.endpoint(arguments) else { return false }
            if endpoint == nil {
                endpoint = remote
            } else {
                warn(.additionalOpenVPNRemotes, at: index)
            }
        case "auth-user-pass":
            guard arguments.isEmpty, login == nil else { return false }
            login = index...index
        case _ where OpenVPNDirective.routing.contains(directive):
            warn(.openVPNRoutingOverride, at: index)
        default:
            return OpenVPNDirective.accepts(directive, arguments: arguments)
        }
        return true
    }

    private mutating func warn(_ kind: ConfigurationIssueKind, at index: Int) {
        if !issues.contains(where: { $0.kind == kind }) {
            issues.append(ConfigurationIssue(line: index + 1, kind: kind))
        }
    }
}
