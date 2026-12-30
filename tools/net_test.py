#!/usr/bin/env python3
"""Network races between copies of the game on this computer, without graphics or players.

    python3 tools/net_test.py [scenario ...]      # all of them: one at a time, about a minute each

Every copy must report the same result, without script errors, and no remote vehicle may jerk.
`rough` sends one guest's traffic through a relay that delays, shuffles and drops packets.
"""
import asyncio, os, random, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# name: (players to wait for, host settings, one dict of settings per guest, relay for the last guest)
SCENARIOS = {
    "clean": (2, {"DR_NET_RACES": "2"}, [{"DR_VEHICLE": "rig"}], None),
    "rough": (2, {}, [{"DR_VEHICLE": "bike"}], (0.03, 0.03, 0.03)),
    "guest_leaves": (3, {}, [{}, {"DR_NET_QUIT": "12"}], None),
    "host_leaves": (2, {"DR_NET_QUIT": "10"}, [{}], None),
    "late_guest": (2, {"DR_NET_RACES": "2"}, [{"DR_NET": "find"}, {"DR_NET_LATE": "16"}], None),
    "wrecks": (2, {"DR_NET_WRECK": "8"}, [{"DR_VEHICLE": "bike", "DR_NET_WRECK": "11"}], None),
    # A whole lap, driven for real: about two minutes.
    "full": (2, {"DR_NET_SHORT": "0"}, [{"DR_NET_SHORT": "0", "DR_VEHICLE": "rally"}], None),
    # Over WebSockets, for browsers: one guest tries the usual kind first, one comes in by the page's secure port.
    "browsers": (3, {"DR_NET_BROWSERS": "1", "DR_TRACK": "skyfire"}, [{}, {"DR_NET": "wss", "DR_LITE": "1"}], None),
    "browser_leaves": (3, {"DR_NET_BROWSERS": "1"}, [{}, {"DR_NET": "wss", "DR_LITE": "1", "DR_NET_QUIT": "12"}], None),
    "restart": (2, {"DR_NET_RESTART": "1"}, [{}, {"DR_NET_LATE": "16"}], None),
}
MAX_JERK = 0.5      # metres in one physics step


class Relay(asyncio.DatagramProtocol):
    """Forwards UDP to the host with `delay` + up to `jitter` seconds, dropping a share `loss`."""
    def __init__(self, port, delay, jitter, loss):
        self.port, self.delay, self.jitter, self.loss, self.guest, self.up = port, delay, jitter, loss, None, None

    def connection_made(self, transport):
        self.down = transport

    def later(self, send, data):
        if random.random() >= self.loss:
            asyncio.get_running_loop().call_later(self.delay + random.random() * self.jitter, send, data)

    def datagram_received(self, data, addr):
        self.guest = addr
        if self.up is None:
            self.up = asyncio.ensure_future(asyncio.get_running_loop().create_datagram_endpoint(
                lambda: Back(self), remote_addr=("127.0.0.1", self.port)))
        if self.up.done():
            self.later(self.up.result()[0].sendto, data)


class Back(asyncio.DatagramProtocol):
    def __init__(self, relay):
        self.relay = relay

    def datagram_received(self, data, _addr):
        self.relay.later(lambda d: self.relay.down.sendto(d, self.relay.guest), data)


async def play(env):
    env = {**os.environ, "DR_AUTOPILOT": "1", "DR_NO_MUSIC": "1", "DR_TRACK": "rustback", "DR_NET_SHORT": "25", **env}
    p = await asyncio.create_subprocess_exec("godot", "--headless", "--path", ROOT, "--max-fps", "60", "tools/net_probe.tscn",
        env=env, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
    try:
        out, _ = await asyncio.wait_for(p.communicate(), 300)
    except asyncio.TimeoutError:
        p.kill()
        return "TIMED OUT"
    return out.decode(errors="replace")


async def run(name, port):
    count, host, guests, rough = SCENARIOS[name]
    relay = None
    if rough:
        relay, _ = await asyncio.get_running_loop().create_datagram_endpoint(lambda: Relay(port, *rough), local_addr=("127.0.0.1", port + 1))
    jobs = [play({"DR_NET": "host", "DR_NET_PLAYERS": str(count), "DR_NET_PORT": str(port), **host})]
    for i, g in enumerate(guests):
        through = relay and i == len(guests) - 1
        jobs.append(play({"DR_NET": "127.0.0.1", "DR_NET_PORT": str(port + 1 if through else port), **g}))
    logs = await asyncio.gather(*jobs)
    if relay:
        relay.close()
    problems = []
    results = [re.findall(r"^Result: (.*)$", l, re.M) for l in logs]
    jerks = [float(x) for l in logs for x in re.findall(r"largest jerk ([\d.]+) m", l)]
    for i, l in enumerate(logs):
        if "TIMED OUT" in l or "no race" in l or re.search(r"SCRIPT ERROR|USER ERROR|rpc|RPC", l):
            problems.append(f"copy {i}: " + "; ".join(re.findall(r".*(?:TIMED OUT|no race|SCRIPT ERROR|USER ERROR|rpc|RPC).*", l)[:3]))
    races = int(host.get("DR_NET_RACES", "1"))
    if name == "host_leaves":
        if "Closed: The host has left" not in logs[1]:
            problems.append("the guest wasn't told that the host left")
    else:
        if len(results[0]) != races:
            problems.append(f"{len(results[0])} results from the host, not {races}")
        for i, r in enumerate(results[1:], 1):
            leaves = "DR_NET_QUIT" in guests[i - 1]
            expected = [] if leaves else results[0][-1:] if "DR_NET_LATE" in guests[i - 1] else results[0]
            if r != expected:
                problems.append(f"copy {i} says {r}, the host {results[0]}")
    if name in ("wrecks", "full"):
        # What each machine says happened to whom, and in which order, must match.
        told = [{who: re.findall(rf"^(?:Wreck|Back): {re.escape(who)}.*$", l, re.M) for who in re.findall(r"^Wreck: (.*) \w+$", l, re.M)} for l in logs]
        print("      ", told[0])
        if told[0] != told[1]:
            problems.append(f"wrecks differ: {told}")
        if name == "wrecks" and not {"Host", "Guest"} <= set(told[0]):
            problems.append("nobody wrecked")
    if jerks and max(jerks) > MAX_JERK:
        problems.append("a remote vehicle jerked")
    out = os.path.join(os.environ.get("NET_TEST_LOGS", ""), "")
    if out:
        for i, l in enumerate(logs):
            open(f"{out}{name}_{i}.txt", "w").write(l)
    print(f"{'FAIL' if problems else 'ok  '} {name}: {results[0]}  largest jerk {max(jerks, default=0):.2f} m", *problems, sep="\n       ", flush=True)
    return not problems


async def main():
    names = sys.argv[1:] or list(SCENARIOS)
    room = asyncio.Semaphore(1)      # one scenario at a time: every copy runs the whole physics

    async def one(i, n):
        async with room:
            return await run(n, 24700 + i * 10)
    good = await asyncio.gather(*(one(i, n) for i, n in enumerate(names)))
    print("NET TEST", "PASS" if all(good) else "FAIL")
    sys.exit(0 if all(good) else 1)

asyncio.run(main())
