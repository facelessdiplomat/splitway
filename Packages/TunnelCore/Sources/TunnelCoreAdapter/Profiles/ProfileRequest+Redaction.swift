#if os(macOS)
    extension ProfileRequest: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
        var description: String {
            "ProfileRequest(redacted)"
        }

        var debugDescription: String {
            description
        }

        var customMirror: Mirror {
            Mirror(self, children: [])
        }
    }
#endif
