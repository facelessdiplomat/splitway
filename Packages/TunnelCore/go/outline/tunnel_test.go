package outline

import (
	"bytes"
	"context"
	"io"
	"net"
	"net/netip"
	"testing"
	"time"

	"github.com/shadowsocks/go-shadowsocks2/socks"
	"go.uber.org/goleak"
	"golang.getoutline.org/sdk/transport"
	"golang.getoutline.org/sdk/transport/shadowsocks"
	"golang.org/x/net/dns/dnsmessage"
	"golang.zx2c4.com/wireguard/tun/netstack"
)

const (
	testCipher   = "chacha20-ietf-poly1305"
	testPassword = "memory-only"
	testTimeout  = 5 * time.Second
)

func TestMain(m *testing.M) {
	goleak.VerifyTestMain(m)
}

type streamPipe struct{ net.Conn }

func (streamPipe) CloseRead() error  { return nil }
func (streamPipe) CloseWrite() error { return nil }

func startInMemory(t *testing.T, password string) (*Tunnel, *netstack.Net, net.Conn, *shadowsocks.EncryptionKey) {
	t.Helper()
	device, network, err := netstack.CreateNetTUN([]netip.Addr{
		netip.MustParseAddr("192.0.2.10"), netip.MustParseAddr("2001:db8::10"),
	}, nil, 1280)
	if err != nil {
		t.Fatal(err)
	}
	key, err := shadowsocks.NewEncryptionKey(testCipher, password)
	if err != nil {
		t.Fatal(err)
	}
	local, server := net.Pipe()
	server.SetDeadline(time.Now().Add(testTimeout))
	t.Cleanup(func() {
		server.Close()
		local.Close()
	})
	stream := transport.FuncStreamEndpoint(func(context.Context) (transport.StreamConn, error) { return streamPipe{local}, nil })
	packet := transport.FuncPacketEndpoint(func(context.Context) (net.Conn, error) { return local, nil })
	tunnel, err := start(device, stream, packet, testCipher, password)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(tunnel.Stop)
	return tunnel, network, server, key
}

func TestForwardsTCPToTheEncryptedProxyWithTheOriginalDestination(t *testing.T) {
	tunnel, network, server, key := startInMemory(t, testPassword)
	destination := netip.MustParseAddrPort("198.51.100.12:443")
	ctx, cancel := context.WithTimeout(t.Context(), testTimeout)
	defer cancel()
	client, err := network.DialContextTCPAddrPort(ctx, destination)
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()
	client.SetDeadline(time.Now().Add(testTimeout))
	if _, err := client.Write([]byte("request")); err != nil {
		t.Fatal(err)
	}
	reader := shadowsocks.NewReader(server, key)
	addr, err := socks.ReadAddr(reader)
	if err != nil || addr.String() != destination.String() {
		t.Fatalf("proxy target %v, error %v", addr, err)
	}
	request := make([]byte, 7)
	if _, err := io.ReadFull(reader, request); err != nil || string(request) != "request" {
		t.Fatalf("decrypted request %q, error %v", request, err)
	}
	if _, err := shadowsocks.NewWriter(server, key).Write([]byte("reply")); err != nil {
		t.Fatal(err)
	}
	response := make([]byte, 5)
	if _, err := io.ReadFull(client, response); err != nil || string(response) != "reply" {
		t.Fatalf("decrypted reply %q, error %v", response, err)
	}
	client.Close()
	tunnel.Stop()
	if received, sent := tunnel.Stats(); received < 5 || sent < 7 {
		t.Fatalf("received %d, sent %d", received, sent)
	}
}

func TestForwardsIPv6UDPThroughTheEncryptedProxyWithoutMergingDatagrams(t *testing.T) {
	_, network, server, key := startInMemory(t, testPassword)
	proxy := shadowsocks.NewPacketConn(server, key)
	destination := netip.MustParseAddrPort("[2001:db8::53]:53")
	client, err := network.DialUDPAddrPort(netip.AddrPort{}, destination)
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()
	client.SetDeadline(time.Now().Add(testTimeout))
	for _, payload := range []string{"first", "second"} {
		if _, err := client.Write([]byte(payload)); err != nil {
			t.Fatal(err)
		}
		buffer := make([]byte, 256)
		count, addr, err := proxy.ReadFrom(buffer)
		if err != nil || string(buffer[:count]) != payload || addr.String() != destination.String() {
			t.Fatalf("decrypted datagram %q to %v, error %v", buffer[:count], addr, err)
		}
		if _, err := proxy.WriteTo(buffer[:count], addr); err != nil {
			t.Fatal(err)
		}
		n, err := client.Read(buffer)
		if err != nil || string(buffer[:n]) != payload {
			t.Fatalf("datagram %q, error %v", buffer[:n], err)
		}
	}
}

func TestRejectsInvalidCredentialsAndClosesDevice(t *testing.T) {
	for _, test := range []struct{ endpoint, cipher, password string }{
		{"192.0.2.1:0", testCipher, testPassword},
		{"192.0.2.1:443", "none", testPassword},
		{"192.0.2.1:443", testCipher, ""},
	} {
		device, _, err := netstack.CreateNetTUN(nil, nil, 1280)
		if err != nil {
			t.Fatal(err)
		}
		tunnel, err := Start(device, netip.MustParseAddrPort(test.endpoint), test.cipher, test.password)
		if err == nil {
			tunnel.Stop()
			t.Fatal("invalid profile accepted")
		}
		<-device.Events()
		select {
		case _, open := <-device.Events():
			if open {
				t.Fatal("device still open")
			}
		case <-time.After(testTimeout):
			t.Fatal("device still open")
		}
	}
}

type interruptedStream struct{ streamPipe }

func (interruptedStream) Read([]byte) (int, error) { return 0, io.ErrUnexpectedEOF }

func TestTransportErrorCancelsBothDirections(t *testing.T) {
	client, local := net.Pipe()
	defer client.Close()
	remote, server := net.Pipe()
	defer server.Close()
	tunnel := Tunnel{ctx: t.Context()}
	done := make(chan struct{})
	go func() {
		defer close(done)
		tunnel.relay(streamPipe{local}, interruptedStream{streamPipe{remote}}, 0)
	}()
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("proxy read failure left the client side blocked")
	}
}

func TestShutdownCancelsAnInflightProxyDial(t *testing.T) {
	device, network, err := netstack.CreateNetTUN([]netip.Addr{netip.MustParseAddr("192.0.2.10")}, nil, 1280)
	if err != nil {
		t.Fatal(err)
	}
	dialing := make(chan struct{})
	stream := transport.FuncStreamEndpoint(func(ctx context.Context) (transport.StreamConn, error) {
		close(dialing)
		<-ctx.Done()
		return nil, ctx.Err()
	})
	packet := transport.FuncPacketEndpoint(func(context.Context) (net.Conn, error) { return nil, net.ErrClosed })
	tunnel, err := start(device, stream, packet, testCipher, testPassword)
	if err != nil {
		t.Fatal(err)
	}
	defer tunnel.Stop()
	if !tunnel.Available() {
		t.Fatal("new tunnel unavailable")
	}
	ctx, cancel := context.WithTimeout(t.Context(), testTimeout)
	defer cancel()
	done := make(chan error, 1)
	go func() {
		client, err := network.DialContextTCPAddrPort(ctx, netip.MustParseAddrPort("198.51.100.4:443"))
		if err == nil {
			client.Close()
		}
		done <- err
	}()
	select {
	case <-dialing:
	case <-ctx.Done():
		t.Fatal(ctx.Err())
	}
	tunnel.Stop()
	if tunnel.Available() {
		t.Fatal("stopped tunnel still available")
	}
	select {
	case dialErr := <-done:
		if dialErr == nil {
			t.Fatal("unexpected direct connection")
		}
	case <-ctx.Done():
		t.Fatal(ctx.Err())
	}
}

func TestForwardsSeveralSessionsToOneDNSResolver(t *testing.T) {
	device, network, err := netstack.CreateNetTUN([]netip.Addr{netip.MustParseAddr("192.0.2.10")}, nil, 1280)
	if err != nil {
		t.Fatal(err)
	}
	key, err := shadowsocks.NewEncryptionKey(testCipher, testPassword)
	if err != nil {
		t.Fatal(err)
	}
	servers := make(chan net.Conn, 2)
	stream := transport.FuncStreamEndpoint(func(context.Context) (transport.StreamConn, error) { return nil, net.ErrClosed })
	packet := transport.FuncPacketEndpoint(func(context.Context) (net.Conn, error) {
		local, remote := net.Pipe()
		servers <- remote
		return local, nil
	})
	tunnel, err := start(device, stream, packet, testCipher, testPassword)
	if err != nil {
		t.Fatal(err)
	}
	defer tunnel.Stop()
	resolver := netip.MustParseAddrPort("192.0.2.12:53")
	for _, query := range []string{"A", "AAAA"} {
		conn, err := network.DialUDPAddrPort(netip.AddrPort{}, resolver)
		if err != nil {
			t.Fatal(err)
		}
		defer conn.Close()
		if _, err := conn.Write([]byte(query)); err != nil {
			t.Fatal(err)
		}
		select {
		case server := <-servers:
			defer server.Close()
			server.SetDeadline(time.Now().Add(testTimeout))
			buf := make([]byte, 100)
			n, addr, err := shadowsocks.NewPacketConn(server, key).ReadFrom(buf)
			if err != nil || string(buf[:n]) != query || addr.String() != resolver.String() {
				t.Fatalf("DNS packet %q %v", buf[:n], err)
			}
		case <-time.After(testTimeout):
			t.Fatal("DNS session not forwarded")
		}
	}
}

func TestConcurrentTunnelsIsolateIdenticalUDPFlowsAndTheirDNSReplies(t *testing.T) {
	source := netip.MustParseAddrPort("192.0.2.10:40501")
	resolver := netip.MustParseAddrPort("192.0.2.53:53")
	open := func(password string) (*Tunnel, net.Conn, net.PacketConn) {
		t.Helper()
		tunnel, stack, server, key := startInMemory(t, password)
		client, err := stack.DialUDPAddrPort(source, resolver)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { client.Close() })
		client.SetDeadline(time.Now().Add(testTimeout))
		return tunnel, client, shadowsocks.NewPacketConn(server, key)
	}
	first, browser, firstPeer := open("browser-test-key")
	second, mail, secondPeer := open("mail-test-key")

	sendQuery := func(client net.Conn, name string) []byte {
		t.Helper()
		query := dnsmessage.Message{
			Header: dnsmessage.Header{ID: 7, RecursionDesired: true},
			Questions: []dnsmessage.Question{
				{Name: dnsmessage.MustNewName(name), Type: dnsmessage.TypeA, Class: dnsmessage.ClassINET},
			},
		}
		data, err := query.Pack()
		if err != nil {
			t.Fatal(err)
		}
		if _, err = client.Write(data); err != nil {
			t.Fatal(err)
		}
		return data
	}
	answer := func(peer net.PacketConn, client net.Conn, query []byte) {
		t.Helper()
		buffer := make([]byte, 512)
		n, addr, err := peer.ReadFrom(buffer)
		if err != nil || addr.String() != resolver.String() || !bytes.Equal(buffer[:n], query) {
			t.Fatalf("unexpected query at %v, error %v", addr, err)
		}
		var response dnsmessage.Message
		if err := response.Unpack(query); err != nil {
			t.Fatal(err)
		}
		response.Response = true
		reply, err := response.Pack()
		if err != nil {
			t.Fatal(err)
		}
		if _, err = peer.WriteTo(reply, addr); err != nil {
			t.Fatal(err)
		}
		n, err = client.Read(buffer)
		if err != nil || !bytes.Equal(buffer[:n], reply) {
			t.Fatalf("unexpected DNS reply, error %v", err)
		}
	}

	browserQuery := sendQuery(browser, "browser.example.")
	mailQuery := sendQuery(mail, "mail.example.")
	answer(secondPeer, mail, mailQuery)
	answer(firstPeer, browser, browserQuery)
	first.Stop()
	if first.Available() || !second.Available() {
		t.Fatal("unexpected tunnel availability after first stop")
	}
	next := sendQuery(mail, "still-running.example.")
	answer(secondPeer, mail, next)
	second.Stop()

	if rx, tx := first.Stats(); rx != uint64(len(browserQuery)) || tx != rx {
		t.Fatalf("browser tunnel counters received %d, sent %d", rx, tx)
	}
	if rx, tx := second.Stats(); rx != uint64(len(mailQuery)+len(next)) || tx != rx {
		t.Fatalf("mail tunnel counters received %d, sent %d", rx, tx)
	}
}
