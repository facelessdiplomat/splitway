package outline

import (
	"golang.zx2c4.com/wireguard/tun"
	"gvisor.dev/gvisor/pkg/buffer"
	"gvisor.dev/gvisor/pkg/tcpip"
	"gvisor.dev/gvisor/pkg/tcpip/header"
	"gvisor.dev/gvisor/pkg/tcpip/stack"
)

const utunHeaderSize = 4

func (t *Tunnel) monitor(events <-chan tun.Event) {
	for {
		select {
		case <-t.ctx.Done():
			return
		case event, open := <-events:
			if !open {
				return
			}
			if event&tun.EventMTUUpdate != 0 {
				if mtu, err := t.device.MTU(); err == nil && mtu >= header.IPv4MinimumSize && mtu <= 65535 {
					t.link.SetMTU(uint32(mtu))
				}
			}
		}
	}
}

func (t *Tunnel) readDevice() {
	packets := [][]byte{make([]byte, utunHeaderSize+65535)}
	sizes := make([]int, 1)
	for {
		count, err := t.device.Read(packets, sizes, utunHeaderSize)
		if err != nil {
			t.cancel()
			return
		}
		if count == 0 || sizes[0] == 0 || t.ctx.Err() != nil {
			continue
		}
		bytes := packets[0][utunHeaderSize : utunHeaderSize+sizes[0]]
		var protocol tcpip.NetworkProtocolNumber
		switch bytes[0] >> 4 {
		case 4:
			protocol = header.IPv4ProtocolNumber
		case 6:
			protocol = header.IPv6ProtocolNumber
		default:
			continue
		}
		packet := stack.NewPacketBuffer(stack.PacketBufferOptions{Payload: buffer.MakeWithData(bytes)})
		t.link.InjectInbound(protocol, packet)
		packet.DecRef()
	}
}

func (t *Tunnel) writeDevice() {
	defer close(t.writerDone)
	for t.ctx.Err() == nil {
		packet := t.link.ReadContext(t.ctx)
		if packet == nil {
			return
		}
		bytes := make([]byte, utunHeaderSize, utunHeaderSize+packet.Size())
		for _, part := range packet.AsSlices() {
			bytes = append(bytes, part...)
		}
		packet.DecRef()
		if _, err := t.device.Write([][]byte{bytes}, utunHeaderSize); err != nil {
			t.cancel()
			return
		}
	}
}
