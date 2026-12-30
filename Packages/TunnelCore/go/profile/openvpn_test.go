package profile

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/pem"
	"errors"
	"math/big"
	"net"
	"net/netip"
	"slices"
	"strings"
	"testing"
	"time"

	openvpn "github.com/n0madic/go-openvpn"
	"golang.zx2c4.com/wireguard/tun/netstack"
	"splitway/tunnelcore/fdtunnel"
)

func TestParseOpenVPNRejectsReferencesAndUntrustedInput(t *testing.T) {
	for _, text := range []string{
		"ca /etc/hosts", "auth-user-pass credentials", "remote example.invalid\n<auth-user-pass>\nalice\n</auth-user-pass>",
		"auth-user-pass", "cipher AES-256-CBC", "remote vpn.example 1194\ntls-auth secret",
	} {
		_, err := parseOpenVPN(text)
		if !errors.Is(err, fdtunnel.ErrConfigurationRejected) || strings.Contains(err.Error(), text) {
			t.Fatalf("expected a redacted configuration failure, got %v", err)
		}
	}
}

func TestOpenVPNUsesInlineCredentialsAndVerifiedName(t *testing.T) {
	publicKey, key, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	authority := &x509.Certificate{SerialNumber: big.NewInt(1), IsCA: true, BasicConstraintsValid: true}
	der, err := x509.CreateCertificate(rand.Reader, authority, authority, publicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	certificate := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})
	text := "client\ndev tun\nremote 192.0.2.15 443 tcp\nverify-x509-name gateway.example name\n<ca>\n" +
		string(certificate) + "</ca>\n<tls-crypt>\nkey\n</tls-crypt>\n<auth-user-pass>\nalice\npass#word\n</auth-user-pass>\n"
	config, err := parseOpenVPN(strings.ReplaceAll(text, "\n", "\r\n"))
	if err != nil {
		t.Fatal(err)
	}
	if config.Username != "alice" || config.Password != "pass#word" || config.Network != "tcp" ||
		config.TLSConfig.InsecureSkipVerify || config.TLSConfig.ServerName != "gateway.example" || config.TLSConfig.RootCAs == nil {
		t.Fatal("credentials, transport or certificate policy changed")
	}
	if _, err = parseOpenVPN(text + "auth-user-pass /etc/passwd\n"); err == nil {
		t.Fatal("accepted an external file")
	}
	if _, err = parseOpenVPN(text + "tls-cipher ignored\n"); err == nil {
		t.Fatal("silently ignored TLS restriction")
	}
}

func TestPushedInterfaceAndDNS(t *testing.T) {
	local := netip.MustParseAddr("10.8.0.3")
	dns := netip.MustParseAddr("10.8.0.1")
	assigned, err := openVPNInterface(openvpn.PushReply{LocalIP: local, DNS: []netip.Addr{dns, netip.MustParseAddr("2001:db8::53")}}, 1380)
	if err != nil || !slices.Equal(assigned.Addresses, []netip.Addr{local}) || !slices.Equal(assigned.DNS, []netip.Addr{dns}) || assigned.MTU != 1380 {
		t.Fatalf("invalid plan: %+v %v", assigned, err)
	}
	if _, err := openVPNInterface(openvpn.PushReply{}, 1400); err == nil {
		t.Fatal("accepted absent tunnel address")
	}
	assigned, err = openVPNInterface(openvpn.PushReply{LocalIP: local}, 1400)
	if err != nil || !slices.Equal(assigned.DNS, []netip.Addr{netip.MustParseAddr("1.1.1.1")}) {
		t.Fatal("missing tunnel DNS fallback")
	}
}

func TestOpenVPNPacketPumpForwardsIPAndStops(t *testing.T) {
	local := netip.MustParseAddr("10.8.0.3")
	device, stack, err := netstack.CreateNetTUN([]netip.Addr{local}, nil, 1400)
	if err != nil {
		t.Fatal(err)
	}
	client, peer := net.Pipe()
	defer peer.Close()
	peer.SetDeadline(time.Now().Add(2 * time.Second))
	pump := startPacketPump(device, client, client.Close)
	defer pump.Stop()
	udp, err := stack.DialUDPAddrPort(netip.AddrPort{}, netip.MustParseAddrPort("192.0.2.1:53"))
	if err != nil {
		t.Fatal(err)
	}
	defer udp.Close()
	payload := []byte("test dns request")
	if _, err := udp.Write(payload); err != nil {
		t.Fatal(err)
	}
	packet := make([]byte, 2048)
	count, err := peer.Read(packet)
	if err != nil || count != 28+len(payload) || !slices.Equal(packet[28:count], payload) {
		t.Fatalf("unexpected outbound packet %d %v", count, err)
	}
	pump.Stop()
	_, sent := pump.Stats()
	if sent != uint64(count) {
		t.Fatalf("sent %d", sent)
	}
}

func TestMalformedProfileNeverStarts(t *testing.T) {
	for _, text := range []string{"{}", "bad", "{\"openVPN\":\"invalid\"}"} {
		if _, err := Prepare(context.Background(), text); err == nil {
			t.Fatal("accepted invalid profile")
		}
	}
}

func TestMapsOpenVPNAuthenticationAndCertificateFailuresWithoutExposingDetails(t *testing.T) {
	if openVPNFailure(openvpn.ErrAuthFailed) != fdtunnel.ErrConfigurationRejected {
		t.Fatal("bad credentials should prompt profile review")
	}
	if openVPNFailure(&tls.CertificateVerificationError{Err: errors.New("private details")}) != fdtunnel.ErrConfigurationRejected {
		t.Fatal("bad certificate should prompt profile review")
	}
	if openVPNFailure(context.DeadlineExceeded) != fdtunnel.ErrDeviceUnavailable {
		t.Fatal("timeout should be a connection issue")
	}
}

func TestIPv6OnlyUsedWhenAssignedAndMTUAllowsIt(t *testing.T) {
	push := openvpn.PushReply{
		LocalIP:  netip.MustParseAddr("10.3.0.2"),
		LocalIP6: netip.MustParsePrefix("2001:db8::3/64"),
		DNS:      []netip.Addr{netip.MustParseAddr("2001:db8::53")},
	}
	for _, test := range []struct{ mtu, addresses int }{{1270, 1}, {1280, 2}, {1500, 2}} {
		settings, err := openVPNInterface(push, test.mtu)
		if err != nil || len(settings.Addresses) != test.addresses || settings.DNS[0].Is6() != (test.addresses == 2) {
			t.Fatalf("invalid settings at MTU %d: %+v", test.mtu, settings)
		}
	}
}
