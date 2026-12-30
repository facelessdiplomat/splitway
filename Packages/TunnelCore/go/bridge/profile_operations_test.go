//go:build !ios

package main

import (
	"strings"
	"testing"
)

const outlineRequest = `{"server":"192.0.2.1","port":8443,"cipher":"aes-256-gcm","password":"sample-secret"}`

func TestPreparedProfileCanOnlyBeAttachedOnce(t *testing.T) {
	prepared, settings, status := prepareProfile(outlineRequest)
	if status != statusOK || !strings.Contains(settings, "192.0.2.1") || strings.Contains(settings, "sample-secret") {
		t.Fatalf("unexpected profile settings status %d", status)
	}
	handle, status := attachProfile(prepared, -1)
	if status != statusOK {
		t.Fatalf("profile start %d", status)
	}
	defer stopTunnel(handle)
	if _, status := userspaceNetwork(handle); status != statusOK {
		t.Fatal("no userspace network")
	}
	if _, status := attachProfile(prepared, -1); status != statusUnknownHandle {
		t.Fatal("reused a profile")
	}
	if stats, status := tunnelConfiguration(handle); status != statusOK || stats != `{"received":0,"sent":0}` {
		t.Fatal("unexpected initial statistics")
	}
	if status := updateTunnelConfiguration(handle, ""); status != statusConfigurationRejected {
		t.Fatal("accepted WireGuard update")
	}
}

func TestCancelPreparedProfile(t *testing.T) {
	handle, _, status := prepareProfile(outlineRequest)
	if status != statusOK {
		t.Fatal(status)
	}
	discardProfile(handle)
	if _, status := attachProfile(handle, -1); status != statusUnknownHandle {
		t.Fatal("attached discarded profile")
	}
}
