#!/usr/bin/env python3
"""Fake a bad internet connection between BulletMan players (testing only).

Sits between joiners and the host and holds back / drops UDP packets:

    python3 tools/lag_relay.py --listen 24690 --host 127.0.0.1:24680 --ping 100 --jitter 10 --loss 2

Joiners then connect to 127.0.0.1:24690 instead of the host's own port.
--ping is the round trip it adds (half each way), --jitter a random +/- per
packet (in ms, never reordering a direction), --loss the percent of packets
dropped in each direction. --outage A:B cuts the line completely from A to B
seconds after start (a Wi-Fi blip). Send SIGUSR1 to toggle a cut by hand.
Prints a one-line summary every 10 s and at the end.
"""
import argparse
import asyncio
import random
import signal
import socket
import time


class Line:
    def __init__(self, a):
        self.a = a
        self.sent = 0
        self.dropped = 0
        self.last_due = {"up": 0.0, "down": 0.0}
        self.cut = False
        self.t0 = time.monotonic()

    def is_cut(self):
        if self.cut:
            return True
        if self.a.outage:
            t = time.monotonic() - self.t0
            for a, b in self.a.outage:
                if a <= t < b:
                    return True
        return False

    def due(self, way):
        """When a packet sent now arrives: half the ping, jitter, never before the last one."""
        d = self.a.ping / 2000.0 + random.uniform(-self.a.jitter, self.a.jitter) / 1000.0
        at = max(time.monotonic() + max(d, 0.0), self.last_due[way])
        self.last_due[way] = at
        return at

    def lost(self):
        if self.is_cut() or random.random() * 100.0 < self.a.loss:
            self.dropped += 1
            return True
        self.sent += 1
        return False


class Client(asyncio.DatagramProtocol):
    """One socket per joiner toward the host, so the host sees separate players."""

    def __init__(self, relay, addr):
        self.relay = relay
        self.addr = addr
        self.transport = None

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, _addr):
        line = self.relay.line
        if line.lost():
            return
        at = line.due("down")
        loop = asyncio.get_running_loop()
        loop.call_at(loop.time() + (at - time.monotonic()), self.relay.transport.sendto, data, self.addr)


class Relay(asyncio.DatagramProtocol):
    def __init__(self, a):
        self.a = a
        self.line = Line(a)
        self.clients = {}
        self.transport = None

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, addr):
        asyncio.get_running_loop().create_task(self._up(data, addr))

    async def _up(self, data, addr):
        loop = asyncio.get_running_loop()
        c = self.clients.get(addr)
        if c is None:
            _, c = await loop.create_datagram_endpoint(lambda: Client(self, addr), remote_addr=self.a.host)
            self.clients[addr] = c
        if self.line.lost():
            return
        at = self.line.due("up")
        loop.call_at(loop.time() + (at - time.monotonic()), c.transport.sendto, data)


async def main():
    p = argparse.ArgumentParser()
    p.add_argument("--listen", type=int, default=24690)
    p.add_argument("--host", default="127.0.0.1:24680")
    p.add_argument("--ping", type=float, default=100.0, help="added round trip, ms")
    p.add_argument("--jitter", type=float, default=0.0, help="+/- ms per packet")
    p.add_argument("--loss", type=float, default=0.0, help="percent dropped each way")
    p.add_argument("--outage", action="append", default=[], help="A:B seconds with no traffic at all")
    p.add_argument("--seconds", type=float, default=0.0, help="stop after this long (0 = never)")
    a = p.parse_args()
    h, port = a.host.rsplit(":", 1)
    a.host = (h, int(port))
    a.outage = [tuple(float(x) for x in o.split(":")) for o in a.outage]
    loop = asyncio.get_running_loop()
    relay = Relay(a)
    await loop.create_datagram_endpoint(lambda: relay, local_addr=("127.0.0.1", a.listen), family=socket.AF_INET)

    def toggle():
        relay.line.cut = not relay.line.cut
        print("RELAY line %s" % ("CUT" if relay.line.cut else "back"), flush=True)
    loop.add_signal_handler(signal.SIGUSR1, toggle)
    print("RELAY :%d -> %s:%d ping %.0f ms jitter %.0f loss %.1f%% outages %s" % (
        a.listen, a.host[0], a.host[1], a.ping, a.jitter, a.loss, a.outage), flush=True)
    start = time.monotonic()
    while True:
        await asyncio.sleep(10.0)
        l = relay.line
        print("RELAY %.0fs: passed %d, dropped %d (%.1f%%), joiners %d" % (time.monotonic() - start, l.sent, l.dropped,
              100.0 * l.dropped / max(1, l.sent + l.dropped), len(relay.clients)), flush=True)
        if a.seconds and time.monotonic() - start > a.seconds:
            break


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass
