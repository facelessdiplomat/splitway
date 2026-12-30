#if os(macOS)
    import TunnelConfiguration
    import TunnelEngine

    struct ProfileRequest: Encodable {
        var openVPN: String?
        var server: String?
        var port: UInt16?
        var cipher: String?
        var password: String?

        init(_ profile: TunnelProfile) throws(TunnelEngineError) {
            switch profile {
            case .wireGuard:
                throw .configurationRejected
            case .openVPN(let configuration):
                openVPN = configuration.text
            case .outline(let key):
                switch key.endpoint.host {
                case .address(let address): server = address.description
                case .name(let name): server = name.description
                }
                port = key.endpoint.port.value
                cipher = key.cipher
                password = key.password
            }
        }
    }
#endif
