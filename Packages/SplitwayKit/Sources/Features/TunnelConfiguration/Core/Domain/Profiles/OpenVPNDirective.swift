enum OpenVPNDirective {
    static let routing: Set<String> = [
        "route", "route-ipv6", "route-gateway", "route-metric", "route-delay", "route-noexec", "route-nopull",
        "redirect-gateway", "redirect-private", "dhcp-option", "register-dns", "block-outside-dns",
    ]

    private static let clientOptions: Set<String> = [
        "client", "tls-client", "pull", "nobind", "persist-key", "persist-tun", "mute", "mute-replay-warnings",
        "verb", "auth-nocache", "explicit-exit-notify", "resolv-retry", "keepalive", "ping", "ping-restart",
        "ping-exit", "topology", "tun-mtu", "tun-mtu-extra", "link-mtu", "mssfix", "rcvbuf", "sndbuf", "fast-io",
        "connect-retry", "connect-retry-max", "connect-timeout", "remote-random", "reneg-sec", "push-peer-info",
    ]

    private static let transports: Set<String> = [
        "udp", "udp4", "udp6", "tcp", "tcp-client", "tcp4-client", "tcp6-client", "tcp4", "tcp6",
    ]

    private static let ciphers: Set<String> = ["AES-256-GCM", "AES-128-GCM", "CHACHA20-POLY1305"]

    static func endpoint(_ arguments: [String]) -> Endpoint? {
        guard (1...3).contains(arguments.count), arguments.count < 3 || transports.contains(arguments[2]) else {
            return nil
        }
        let host = arguments[0]
        let port = arguments.count > 1 ? arguments[1] : "1194"
        let server = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        return try? Endpoint("\(server):\(port)")
    }

    static func accepts(_ name: String, arguments: [String]) -> Bool {
        if clientOptions.contains(name) { return true }
        if name == "verify-x509-name" {
            return validServerName(arguments)
        }
        if name == "setenv" {
            return arguments == ["opt", "block-outside-dns"] || arguments == ["CLIENT_CERT", "0"]
        }
        guard arguments.count == 1, let value = arguments.first else { return false }
        return accepts(name, value: value)
    }

    private static func validServerName(_ arguments: [String]) -> Bool {
        guard let server = arguments.first,
            arguments.count == 1 || (arguments.count == 2 && arguments[1] == "name")
        else { return false }
        let name = server.hasPrefix("\"") && server.hasSuffix("\"") ? server.dropFirst().dropLast() : server[...]
        return !name.isEmpty && !name.contains(where: { "\"'\\".contains($0) })
    }

    private static func accepts(_ name: String, value: String) -> Bool {
        switch name {
        case "proto": transports.contains(value)
        case "dev", "dev-type": value == "tun"
        case "remote-cert-tls": value == "server"
        case "cipher": ciphers.contains(value)
        case "data-ciphers", "ncp-ciphers":
            value.split(separator: ":", omittingEmptySubsequences: false).allSatisfy { ciphers.contains(String($0)) }
        default: acceptsSecurityOption(name, value: value)
        }
    }

    private static func acceptsSecurityOption(_ name: String, value: String) -> Bool {
        switch name {
        case "auth": ["SHA1", "SHA256", "SHA384", "SHA512"].contains(value.uppercased())
        case "tls-version-min", "tls-version-max": ["1.2", "1.3"].contains(value)
        case "auth-retry": ["nointeract", "none"].contains(value)
        case "key-direction": ["0", "1"].contains(value)
        default: false
        }
    }
}
