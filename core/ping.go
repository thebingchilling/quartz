package core

import (
	"context"
	"net"
	"time"

	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/component/resolver"
)

type PingParams struct {
	Host    string `json:"host"`
	Port    string `json:"port"`
	Timeout int64  `json:"timeout"`
}

// The dial takes the path an outbound reaches its own server by, so a running
// TUN does not carry it.
func handlePing(params *PingParams) *int32 {
	timeout := timeoutFromMillis(params.Timeout, defaultDelayTestTimeout)
	if !delayTestSlots.acquireWithin(context.Background(), timeout) {
		return nil
	}
	defer delayTestSlots.release()

	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	elapsed, err := dialTime(ctx, params.Host, params.Port)
	result := delayFailed
	if err == nil {
		result = max(int32(elapsed.Milliseconds()), 1)
	} else if ctx.Err() != nil {
		result = delayTimedOut
	}
	return &result
}

func dialTime(ctx context.Context, host, port string) (time.Duration, error) {
	ip, err := resolver.ResolveIPWithResolver(ctx, host, resolver.ProxyServerHostResolver)
	if err != nil {
		return 0, err
	}
	start := time.Now()
	conn, err := dialer.DialContext(ctx, "tcp", net.JoinHostPort(ip.String(), port))
	if err != nil {
		return 0, err
	}
	elapsed := time.Since(start)
	_ = conn.Close()
	return elapsed, nil
}
