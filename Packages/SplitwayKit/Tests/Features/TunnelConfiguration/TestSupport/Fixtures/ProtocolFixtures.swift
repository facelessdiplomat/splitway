public enum ProtocolFixtures {
    public static let outline = "ss://Y2hhY2hhMjAtaWV0Zi1wb2x5MTMwNTpzZWNyZXQ@edge.example:444/?outline=1#Lab%20VPN"

    public static let openVPN = """
        client
        dev tun
        proto udp
        remote vpn.example.com 1194
        remote-cert-tls server
        <ca>
        -----BEGIN CERTIFICATE-----
        Y2E=
        -----END CERTIFICATE-----
        </ca>
        <cert>
        -----BEGIN CERTIFICATE-----
        Y2VydA==
        -----END CERTIFICATE-----
        </cert>
        <key>
        -----BEGIN PRIVATE KEY-----
        c2VjcmV0
        -----END PRIVATE KEY-----
        </key>
        <tls-crypt>
        -----BEGIN OpenVPN Static key V1-----
        \(String(repeating: "a", count: 512))
        -----END OpenVPN Static key V1-----
        </tls-crypt>
        """
}
