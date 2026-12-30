package profile

import (
	"context"
	"crypto/tls"
	"errors"
	"net/netip"
	"slices"
	"strings"

	openvpn "github.com/n0madic/go-openvpn"
	"github.com/n0madic/go-openvpn/pkg/ovpn"
	"golang.zx2c4.com/wireguard/tun"
	"splitway/tunnelcore/fdtunnel"
)

func prepareOpenVPN(ctx context.Context, text string) (*Prepared, error) {
	config, err := parseOpenVPN(text)
	if err != nil {
		return nil, err
	}
	config.AutoReconnect = true
	client, err := openvpn.Dial(ctx, config)
	if err != nil {
		return nil, openVPNFailure(err)
	}
	settings, err := openVPNInterface(client.PushedOptions(), client.TunnelMTU())
	if err != nil {
		client.Close()
		return nil, err
	}
	endpoint, err := netip.ParseAddrPort(client.UnderlayRemoteAddr().String())
	if err != nil {
		client.Close()
		return nil, fdtunnel.ErrDeviceUnavailable
	}
	settings.Server = endpoint.Addr().Unmap()
	return &Prepared{
		Interface: settings,
		discard:   func() { client.Close() },
		attach: func(device tun.Device) (link, error) {
			pump := startPacketPump(device, client.Tunnel(), client.Close)
			client.OnReconnect(func(pushed openvpn.PushReply) {
				updated, err := openVPNInterface(pushed, client.TunnelMTU())
				if err != nil || updated.MTU != settings.MTU || !slices.Equal(updated.Addresses, settings.Addresses) || !slices.Equal(updated.DNS, settings.DNS) {
					pump.failed.Store(true)
				}
			})
			return pump, nil
		},
	}, nil
}

func openVPNFailure(err error) error {
	var verification *tls.CertificateVerificationError
	if errors.Is(err, openvpn.ErrAuthFailed) || errors.As(err, &verification) {
		return fdtunnel.ErrConfigurationRejected
	}
	return fdtunnel.ErrDeviceUnavailable
}

func parseOpenVPN(text string) (*openvpn.Config, error) {
	lines := strings.Split(strings.ReplaceAll(text, "\r\n", "\n"), "\n")
	options := &ovpn.ParseOptions{InlineOnly: true}
	for index, line := range lines {
		if strings.TrimSpace(line) != "<auth-user-pass>" {
			continue
		}
		if options.Username != "" || index+3 >= len(lines) || strings.TrimSpace(lines[index+3]) != "</auth-user-pass>" ||
			lines[index+1] == "" || lines[index+2] == "" {
			return nil, fdtunnel.ErrConfigurationRejected
		}
		options.Username, options.Password = lines[index+1], lines[index+2]
		lines[index] = "auth-user-pass"
		clear(lines[index+1 : index+4])
	}
	var firstHost string
	options.PickRemote = func(remotes []ovpn.Remote) ovpn.Remote {
		firstHost = remotes[0].Host
		return remotes[0]
	}
	rejected := false
	options.Warn = func(_ int, directive, _ string) {
		switch directive {
		case "resolv-retry", "tun-mtu", "tun-mtu-extra", "link-mtu", "mssfix", "route", "route-ipv6",
			"route-gateway", "route-metric", "route-delay", "route-noexec", "redirect-gateway", "redirect-private",
			"dhcp-option", "register-dns", "sndbuf", "rcvbuf", "fast-io", "connect-retry", "connect-retry-max",
			"connect-timeout", "topology", "keepalive", "ping", "ping-restart", "ping-exit", "block-outside-dns",
			"setenv", "auth-retry", "push-peer-info", "protocol-flags", "route-nopull":
		default:
			rejected = true
		}
	}
	source := strings.Join(lines, "\n")
	parsed, err := ovpn.Parse(strings.NewReader(source), options)
	if errors.Is(err, ovpn.ErrNoServerIdentity) && firstHost != "" {
		options.ServerNameOverride = firstHost
		parsed, err = ovpn.Parse(strings.NewReader(source), options)
	}
	if err != nil || rejected || parsed.Config.TLSConfig.RootCAs == nil || (parsed.AuthUserPass && options.Username == "") {
		return nil, fdtunnel.ErrConfigurationRejected
	}
	return parsed.Config, nil
}

func openVPNInterface(push openvpn.PushReply, mtu int) (Interface, error) {
	if !push.LocalIP.Is4() || !push.LocalIP.IsGlobalUnicast() || mtu < 576 || mtu > 9000 {
		return Interface{}, fdtunnel.ErrConfigurationRejected
	}
	settings := Interface{Addresses: []netip.Addr{push.LocalIP}, MTU: min(mtu, 1400)}
	if address := push.LocalIP6.Addr(); address.Is6() && address.IsGlobalUnicast() && mtu >= 1280 {
		settings.Addresses = append(settings.Addresses, address)
	}
	for _, server := range push.DNS {
		if server.IsGlobalUnicast() && (server.Is4() || len(settings.Addresses) > 1) {
			settings.DNS = append(settings.DNS, server)
		}
	}
	if len(settings.DNS) == 0 {
		settings.DNS = defaultDNS()
	}
	return settings, nil
}
