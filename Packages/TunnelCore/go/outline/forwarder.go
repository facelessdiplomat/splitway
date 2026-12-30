package outline

import (
	"context"
	"io"
	"net"
	"strconv"
	"sync"
	"sync/atomic"
	"time"

	"golang.getoutline.org/sdk/transport"
	"gvisor.dev/gvisor/pkg/tcpip/adapters/gonet"
	"gvisor.dev/gvisor/pkg/tcpip/stack"
	"gvisor.dev/gvisor/pkg/tcpip/transport/tcp"
	"gvisor.dev/gvisor/pkg/tcpip/transport/udp"
	"gvisor.dev/gvisor/pkg/waiter"
)

func destination(id stack.TransportEndpointID) string {
	return net.JoinHostPort(id.LocalAddress.String(), strconv.Itoa(int(id.LocalPort)))
}

func (t *Tunnel) startFlow() bool {
	t.mutex.Lock()
	defer t.mutex.Unlock()
	if t.ctx.Err() != nil || t.activeFlows >= maximumActiveFlows {
		return false
	}
	t.activeFlows++
	t.work.Add(1)
	return true
}

func (t *Tunnel) finishFlow() {
	t.mutex.Lock()
	t.activeFlows--
	t.mutex.Unlock()
	t.work.Done()
}

func (t *Tunnel) forwardTCP(request *tcp.ForwarderRequest) {
	if !t.startFlow() {
		request.Complete(t.ctx.Err() == nil)
		return
	}
	defer t.finishFlow()
	remote, err := t.streams.DialStream(t.ctx, destination(request.ID()))
	if err != nil {
		request.Complete(t.ctx.Err() == nil)
		return
	}
	var queue waiter.Queue
	endpoint, problem := request.CreateEndpoint(&queue)
	request.Complete(problem != nil)
	if problem != nil {
		remote.Close()
		return
	}
	local := gonet.NewTCPConn(&queue, endpoint)
	t.relay(local, remote, 0)
}

func (t *Tunnel) forwardUDP(request *udp.ForwarderRequest) {
	if !t.startFlow() {
		return
	}
	var queue waiter.Queue
	endpoint, problem := request.CreateEndpoint(&queue)
	if problem != nil {
		t.finishFlow()
		return
	}
	local := gonet.NewUDPConn(&queue, endpoint)
	target := request.ID()
	go func() {
		defer t.finishFlow()
		remote, err := t.datagrams.DialPacket(t.ctx, destination(target))
		if err != nil {
			local.Close()
			return
		}
		timeout := time.Minute
		if target.LocalPort == 53 {
			timeout = 5 * time.Second
		}
		t.relay(local, remote, timeout)
	}()
}

func (t *Tunnel) relay(local, remote net.Conn, idle time.Duration) {
	closeBoth := sync.OnceFunc(func() {
		remote.Close()
		local.Close()
	})
	defer closeBoth()
	unregister := context.AfterFunc(t.ctx, closeBoth)
	defer unregister()
	var timer *time.Timer
	if idle > 0 {
		timer = time.AfterFunc(idle, closeBoth)
		defer timer.Stop()
	}
	transfer := func(src, dst net.Conn, counter *atomic.Uint64) {
		buffer := make([]byte, 32*1024)
		for {
			size, readErr := src.Read(buffer)
			if size > 0 || readErr == nil {
				if timer != nil {
					timer.Reset(idle)
				}
				count, err := dst.Write(buffer[:size])
				if count > 0 {
					counter.Add(uint64(count))
				}
				if err != nil || count != size {
					closeBoth()
					return
				}
			}
			if readErr != nil {
				if stream, ok := dst.(transport.StreamConn); !ok || readErr != io.EOF || stream.CloseWrite() != nil {
					closeBoth()
				}
				return
			}
		}
	}
	var copies sync.WaitGroup
	copies.Go(func() { transfer(local, remote, &t.sent) })
	transfer(remote, local, &t.received)
	copies.Wait()
}
