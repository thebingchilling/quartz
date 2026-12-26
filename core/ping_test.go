package core

import (
	"net"
	"syscall"
	"testing"

	"github.com/metacubex/mihomo/component/dialer"
)

func TestPingTimesAHandshakeThroughTheCoreDialer(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	hooked := false
	previous := dialer.DefaultSocketHook
	dialer.DefaultSocketHook = func(string, string, syscall.RawConn) error {
		hooked = true
		return nil
	}
	defer func() { dialer.DefaultSocketHook = previous }()

	host, port, _ := net.SplitHostPort(listener.Addr().String())
	result := handlePing(&PingParams{Host: host, Port: port, Timeout: 2000})
	if result == nil || *result < 1 {
		t.Fatalf("ping = %v, want a positive time", result)
	}
	if !hooked {
		t.Error("the dial skipped the socket hook that keeps it out of the VPN on Android")
	}
}

func TestPingReportsAClosedPortAsFailed(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	host, port, _ := net.SplitHostPort(listener.Addr().String())
	listener.Close()

	result := handlePing(&PingParams{Host: host, Port: port, Timeout: 2000})
	if result == nil || *result != delayFailed {
		t.Fatalf("ping = %v, want %d", result, delayFailed)
	}
}
