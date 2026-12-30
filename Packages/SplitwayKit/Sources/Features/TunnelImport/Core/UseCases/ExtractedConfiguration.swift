import TunnelConfiguration

struct ExtractedConfiguration {
    let source: ImportSource
    let fileName: String?
    let text: String
    let result: TunnelProfileParsingResult

    init(source: ImportSource, fileName: String?, text: String) {
        self.source = source
        self.fileName = fileName
        self.text = text
        result = TunnelProfile.parse(text)
    }
}
