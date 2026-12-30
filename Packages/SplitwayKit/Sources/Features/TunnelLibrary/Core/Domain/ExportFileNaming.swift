import TunnelConfiguration

enum ExportFileNaming {
    private static let unsafeCharacters: Set<Character> = ["/", "\\", ":"]
    private static let replacement: Character = "-"
    private static let firstDisambiguatingNumber = 2

    static func uniqueFileNames(for tunnels: [Tunnel]) -> [String] {
        var takenKeys: Set<String> = []
        return tunnels.map { tunnel in
            let baseName = safeBaseName(of: tunnel.name)
            var candidate = baseName
            var number = firstDisambiguatingNumber
            while !takenKeys.insert(candidate.lowercased()).inserted {
                candidate = "\(baseName) \(number)"
                number += 1
            }
            return candidate + "." + tunnel.profile.fileExtension
        }
    }

    static func fileName(for tunnel: Tunnel) -> String {
        safeBaseName(of: tunnel.name) + "." + tunnel.profile.fileExtension
    }

    private static func safeBaseName(of name: TunnelName) -> String {
        String(name.text.map { character in unsafeCharacters.contains(character) ? replacement : character })
    }
}
