package profile

import (
	"net"
	"sync"
	"sync/atomic"

	"golang.zx2c4.com/wireguard/tun"
)

const (
	packetOffset    = 4
	maximumIPPacket = 65535
)

type packetPump struct {
	device            tun.Device
	stream            net.Conn
	disconnect        func() error
	stopped           sync.Once
	done, receivedAll chan struct{}
	workers           sync.WaitGroup
	received, sent    atomic.Uint64
	failed            atomic.Bool
}

func startPacketPump(device tun.Device, stream net.Conn, disconnect func() error) *packetPump {
	pump := &packetPump{device: device, stream: stream, disconnect: disconnect, done: make(chan struct{}), receivedAll: make(chan struct{})}
	events := device.Events()
	pump.workers.Go(pump.send)
	pump.workers.Go(pump.receive)
	pump.workers.Go(func() {
		for {
			select {
			case _, ok := <-events:
				if !ok {
					return
				}
			case <-pump.done:
				return
			}
		}
	})
	return pump
}

func (p *packetPump) send() {
	defer p.failed.Store(true)
	packets := [][]byte{make([]byte, maximumIPPacket+packetOffset)}
	sizes := make([]int, 1)
	for {
		count, err := p.device.Read(packets, sizes, packetOffset)
		if err != nil {
			return
		}
		if count == 0 || sizes[0] == 0 || p.failed.Load() {
			continue
		}
		packet := packets[0][packetOffset : packetOffset+sizes[0]]
		n, err := p.stream.Write(packet)
		if err != nil || n != len(packet) {
			p.failed.Store(true)
			continue
		}
		p.sent.Add(uint64(n))
	}
}

func (p *packetPump) receive() {
	defer close(p.receivedAll)
	defer p.failed.Store(true)
	buffer := make([]byte, maximumIPPacket+packetOffset)
	for {
		n, err := p.stream.Read(buffer[packetOffset:])
		if err != nil || p.failed.Load() {
			return
		}
		if n == 0 {
			continue
		}
		if _, err := p.device.Write([][]byte{buffer[:packetOffset+n]}, packetOffset); err != nil {
			return
		}
		p.received.Add(uint64(n))
	}
}

func (p *packetPump) Stats() (uint64, uint64) { return p.received.Load(), p.sent.Load() }

func (p *packetPump) Stop() {
	p.stopped.Do(func() {
		p.failed.Store(true)
		close(p.done)
		p.disconnect()
		if p.device.File() == nil {
			<-p.receivedAll
		}
		p.device.Close()
		p.workers.Wait()
	})
}

func (p *packetPump) Available() bool { return !p.failed.Load() }
