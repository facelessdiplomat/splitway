//go:build !ios

package main

import (
	"context"
	"encoding/json"
	"time"

	"golang.zx2c4.com/wireguard/tun/netstack"
	"splitway/tunnelcore/fdtunnel"
	"splitway/tunnelcore/profile"
	"splitway/tunnelcore/usernet"
)

var preparedProfiles = newHandleTable[*profile.Prepared]()

func prepareProfile(document string) (int32, string, tunnelStatus) {
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	prepared, err := profile.Prepare(ctx, document)
	if err != nil {
		return 0, "", statusOf(err)
	}
	settings, err := json.Marshal(prepared.Interface)
	if err != nil {
		prepared.Discard()
		return 0, "", statusInternalFailure
	}
	return preparedProfiles.add(prepared), string(settings), statusOK
}

func discardProfile(handle int32) tunnelStatus {
	prepared, found := preparedProfiles.remove(handle)
	if !found {
		return statusUnknownHandle
	}
	prepared.Discard()
	return statusOK
}

func attachProfile(handle int32, descriptor int) (int32, tunnelStatus) {
	prepared, found := preparedProfiles.remove(handle)
	if !found {
		return 0, statusUnknownHandle
	}
	if descriptor == -1 {
		settings := prepared.Interface
		device, stack, err := netstack.CreateNetTUN(settings.Addresses, settings.DNS, settings.MTU)
		if err != nil {
			prepared.Discard()
			return 0, statusTunnelInterfaceUnavailable
		}
		tunnel, err := prepared.Attach(device)
		if err != nil {
			return 0, statusOf(err)
		}
		return runningDevices.add(usernet.NewNetwork(stack, tunnel)), statusOK
	}
	device, err := fdtunnel.OpenTunnelInterface(descriptor)
	if err != nil {
		prepared.Discard()
		return 0, statusOf(err)
	}
	tunnel, err := prepared.Attach(device)
	if err != nil {
		return 0, statusOf(err)
	}
	return runningDevices.add(tunnel), statusOK
}
