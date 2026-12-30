package profile

import (
	"context"
	"encoding/json"
	"net"
	"net/netip"

	"golang.zx2c4.com/wireguard/tun"
	"splitway/tunnelcore/fdtunnel"
	"splitway/tunnelcore/outline"
)

type Interface struct {
	Addresses []netip.Addr `json:"addresses"`
	DNS       []netip.Addr `json:"dns"`
	MTU       int          `json:"mtu"`
	Server    netip.Addr   `json:"server"`
}

func defaultDNS() []netip.Addr {
	return []netip.Addr{netip.AddrFrom4([4]byte{1, 1, 1, 1})}
}

type request struct {
	OpenVPN  string `json:"openVPN"`
	Server   string `json:"server"`
	Port     uint16 `json:"port"`
	Cipher   string `json:"cipher"`
	Password string `json:"password"`
}

type Prepared struct {
	Interface Interface
	attach    func(tun.Device) (link, error)
	discard   func()
}

type link interface {
	Available() bool
	Stats() (uint64, uint64)
	Stop()
}

type Device struct{ link }

func Prepare(ctx context.Context, document string) (*Prepared, error) {
	var input request
	if err := json.Unmarshal([]byte(document), &input); err != nil {
		return nil, fdtunnel.ErrConfigurationRejected
	}
	if input.OpenVPN != "" {
		return prepareOpenVPN(ctx, input.OpenVPN)
	}
	if input.Server == "" || input.Port == 0 || input.Password == "" || input.Cipher == "" {
		return nil, fdtunnel.ErrConfigurationRejected
	}
	addresses, err := net.DefaultResolver.LookupNetIP(ctx, "ip", input.Server)
	if err != nil || len(addresses) == 0 {
		return nil, fdtunnel.ErrDeviceUnavailable
	}
	endpoint := netip.AddrPortFrom(addresses[0].Unmap(), input.Port)
	return &Prepared{
		Interface: Interface{
			Addresses: []netip.Addr{netip.MustParseAddr("198.18.0.1"), netip.MustParseAddr("fd00:5357::1")},
			DNS:       defaultDNS(), MTU: 1280, Server: endpoint.Addr(),
		},
		discard: func() {},
		attach: func(device tun.Device) (link, error) {
			return outline.Start(device, endpoint, input.Cipher, input.Password)
		},
	}, nil
}

func (p *Prepared) Discard() { p.discard() }

func (p *Prepared) Attach(device tun.Device) (*Device, error) {
	connected, err := p.attach(device)
	if err != nil {
		return nil, fdtunnel.ErrConfigurationRejected
	}
	return &Device{connected}, nil
}

func (d *Device) Apply(string) error { return fdtunnel.ErrConfigurationRejected }
func (d *Device) BumpSockets() error { return nil }

func (d *Device) Configuration() (string, error) {
	if !d.Available() {
		return "", fdtunnel.ErrDeviceUnavailable
	}
	received, sent := d.Stats()
	encoded, err := json.Marshal(struct {
		Received uint64 `json:"received"`
		Sent     uint64 `json:"sent"`
	}{received, sent})
	return string(encoded), err
}
