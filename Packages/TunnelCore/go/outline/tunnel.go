package outline

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sync"
	"sync/atomic"
	"time"

	"golang.getoutline.org/sdk/transport"
	"golang.getoutline.org/sdk/transport/shadowsocks"
	"golang.zx2c4.com/wireguard/tun"
	"gvisor.dev/gvisor/pkg/tcpip"
	"gvisor.dev/gvisor/pkg/tcpip/header"
	"gvisor.dev/gvisor/pkg/tcpip/link/channel"
	"gvisor.dev/gvisor/pkg/tcpip/network/ipv4"
	"gvisor.dev/gvisor/pkg/tcpip/network/ipv6"
	"gvisor.dev/gvisor/pkg/tcpip/stack"
	"gvisor.dev/gvisor/pkg/tcpip/transport/tcp"
	"gvisor.dev/gvisor/pkg/tcpip/transport/udp"
)

const (
	networkInterface          = 1
	maximumPendingConnections = 256
	maximumActiveFlows        = 2048
	packetQueueDepth          = 1024
)

type Tunnel struct {
	device      tun.Device
	stack       *stack.Stack
	link        *channel.Endpoint
	streams     transport.StreamDialer
	datagrams   transport.PacketDialer
	ctx         context.Context
	cancel      context.CancelFunc
	stopOnce    sync.Once
	work        sync.WaitGroup
	writerDone  chan struct{}
	mutex       sync.Mutex
	activeFlows int
	received    atomic.Uint64
	sent        atomic.Uint64
}

func Start(device tun.Device, server netip.AddrPort, cipher, password string) (*Tunnel, error) {
	if !server.IsValid() || server.Port() == 0 || server.Addr().IsUnspecified() {
		device.Close()
		return nil, errors.New("invalid Outline server")
	}
	dialer := net.Dialer{Timeout: 15 * time.Second}
	stream := &transport.TCPEndpoint{Dialer: dialer, Address: server.String()}
	packet := &transport.UDPEndpoint{Dialer: dialer, Address: server.String()}
	return start(device, stream, packet, cipher, password)
}

func start(device tun.Device, stream transport.StreamEndpoint, packet transport.PacketEndpoint, cipher, password string) (*Tunnel, error) {
	tunnel, err := newTunnel(device, stream, packet, cipher, password)
	if err != nil {
		device.Close()
		return nil, err
	}
	tunnel.ctx, tunnel.cancel = context.WithCancel(context.Background())
	if err := tunnel.attachNetwork(); err != nil {
		tunnel.cancel()
		tunnel.stack.Destroy()
		tunnel.link.Close()
		device.Close()
		return nil, err
	}
	events := device.Events()
	tunnel.work.Go(func() { tunnel.monitor(events) })
	tunnel.work.Go(tunnel.readDevice)
	tunnel.work.Go(tunnel.writeDevice)
	return tunnel, nil
}

func newTunnel(device tun.Device, stream transport.StreamEndpoint, packet transport.PacketEndpoint, cipher, password string) (*Tunnel, error) {
	mtu, err := device.MTU()
	if err != nil || mtu < header.IPv4MinimumSize || mtu > 65535 {
		return nil, errors.New("invalid Outline interface MTU")
	}
	key, err := shadowsocks.NewEncryptionKey(cipher, password)
	if err != nil || password == "" {
		return nil, errors.New("invalid Outline credentials")
	}
	streams, err := shadowsocks.NewStreamDialer(stream, key)
	if err != nil {
		return nil, err
	}
	listener, err := shadowsocks.NewPacketListener(packet, key)
	if err != nil {
		return nil, err
	}
	return &Tunnel{
		device:     device,
		streams:    streams,
		datagrams:  &transport.PacketListenerDialer{Listener: listener},
		writerDone: make(chan struct{}),
		link:       channel.New(packetQueueDepth, uint32(mtu), ""),
		stack: stack.New(stack.Options{
			NetworkProtocols:   []stack.NetworkProtocolFactory{ipv4.NewProtocol, ipv6.NewProtocol},
			TransportProtocols: []stack.TransportProtocolFactory{tcp.NewProtocol, udp.NewProtocol},
		}),
	}, nil
}

func (t *Tunnel) attachNetwork() error {
	if err := t.stack.CreateNIC(networkInterface, t.link); err != nil {
		return fmt.Errorf("create Outline interface: %s", err)
	}
	if err := t.stack.SetPromiscuousMode(networkInterface, true); err != nil {
		return fmt.Errorf("receive Outline traffic: %s", err)
	}
	if err := t.stack.SetSpoofing(networkInterface, true); err != nil {
		return fmt.Errorf("return Outline traffic: %s", err)
	}
	t.stack.SetRouteTable([]tcpip.Route{
		{Destination: header.IPv4EmptySubnet, NIC: networkInterface},
		{Destination: header.IPv6EmptySubnet, NIC: networkInterface},
	})
	streams := tcp.NewForwarder(t.stack, 0, maximumPendingConnections, t.forwardTCP)
	datagrams := udp.NewForwarder(t.stack, t.forwardUDP)
	t.stack.SetTransportProtocolHandler(tcp.ProtocolNumber, streams.HandlePacket)
	t.stack.SetTransportProtocolHandler(udp.ProtocolNumber, datagrams.HandlePacket)
	return nil
}

func (t *Tunnel) Stop() {
	t.stopOnce.Do(func() {
		t.mutex.Lock()
		t.cancel()
		t.mutex.Unlock()
		if t.device.File() == nil {
			<-t.writerDone
		}
		t.device.Close()
		t.link.Close()
		t.stack.RemoveNIC(networkInterface)
		t.stack.Close()
		t.work.Wait()
		t.stack.Wait()
	})
}

func (t *Tunnel) Stats() (received, sent uint64) {
	return t.received.Load(), t.sent.Load()
}

func (t *Tunnel) Available() bool {
	return t.ctx.Err() == nil
}
