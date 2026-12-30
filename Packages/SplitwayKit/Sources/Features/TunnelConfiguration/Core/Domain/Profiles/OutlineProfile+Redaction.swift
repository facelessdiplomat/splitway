extension OutlineProfile: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        "OutlineProfile(redacted)"
    }

    public var debugDescription: String {
        description
    }

    public var customMirror: Mirror {
        Mirror(self, children: [])
    }
}
