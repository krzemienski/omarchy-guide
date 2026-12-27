#!/usr/bin/env python3
"""The collector against made-up counters: right sums, and no crash when something is missing or strange."""
import importlib.util, os, pathlib, subprocess, sys, tempfile, unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.dont_write_bytecode = True


def machine(files):
    root = tempfile.TemporaryDirectory()
    for path, text in files.items():
        file = pathlib.Path(root.name + path); file.parent.mkdir(parents=True, exist_ok=True); file.write_text(text)
    os.environ["SYSTEM_MONITOR_ROOT"] = root.name
    spec = importlib.util.spec_from_file_location("stats", HERE.parent / "plugin/stats.py")
    stats = importlib.util.module_from_spec(spec); spec.loader.exec_module(stats)
    return root, stats


class Stats(unittest.TestCase):
    def test_cpu_shares(self):
        _, s = machine({})
        got = s.cpu_shares([200, 0, 100, 700, 100, 0, 0, 0], [100, 0, 50, 0, 50, 0, 0, 0])
        self.assertEqual((got["use"], got["user"], got["system"], got["iowait"]), (16.7, 11.1, 5.6, 5.6))
        self.assertEqual(s.cpu_shares([1] * 8, [1] * 8)["use"], 0)  # no time has passed
        self.assertEqual(s.cpu_shares([0] * 8, [9] * 8)["use"], 0)  # counters started again

    def test_memory(self):
        _, s = machine({"/proc/meminfo": "MemTotal: 1000 kB\nMemFree: 100 kB\nMemAvailable: 400 kB\nBuffers: 10 kB\nCached: 300 kB\nShmem: 50 kB\nSReclaimable: 20 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n"})
        m = s.memory()
        self.assertEqual((m["use"], m["cache"], m["swapUse"], m["pressure"], m["squeezed"]), (60.0, 270 * 1024, 0.0, None, None))

    def test_network_counts_hardware_once(self):
        dev = "a|b\nc|d\n" + "".join(f"{n}: {b} 0 0 0 0 0 0 0 {b} 0 0 0 0 0 0 0\n" for n, b in (("lo", 5), ("wlan0", 100), ("wg0", 90), ("docker0", 70)))
        _, s = machine({"/proc/net/dev": dev, "/sys/class/net/wlan0/device/x": "", "/proc/net/route": "I D G F\nwg0 00000000 0100000A 0003 0 0 0\n"})
        self.assertEqual(s.real_interfaces(s.net_counters(), "wg0"), ["wlan0"])
        self.assertEqual(s.default_route(), ("wg0", "10.0.0.1"))

    def test_battery(self):
        base = "/sys/class/power_supply/BAT0/"
        _, s = machine({base + "type": "Battery\n", base + "capacity": "50\n", base + "status": "Discharging\n", base + "energy_now": "40000000\n", base + "energy_full": "80000000\n",
                        base + "energy_full_design": "100000000\n", base + "power_now": "10000000\n", "/sys/class/power_supply/AC/type": "Mains\n"})
        (b,) = s.batteries()
        self.assertEqual((b["level"], b["watts"], b["health"], b["minutes"]), (50, 10.0, 80.0, 240))
        base = "/sys/class/power_supply/BAT1/"  # counted in charge instead of energy
        _, s = machine({base + "type": "Battery", base + "capacity": "50", base + "status": "Charging", base + "charge_now": "2000000", base + "charge_full": "4000000", base + "current_now": "1000000",
                        base + "voltage_now": "12000000", base + "voltage_min_design": "12000000"})
        self.assertEqual((s.batteries()[0]["watts"], s.batteries()[0]["minutes"]), (12.0, 120))

    def test_programs(self):
        def pid(n, name, ticks, start="7"): return {f"/proc/{n}/stat": f"{n} ({name}) S " + " ".join(["0"] * 10) + f" {ticks} 0 " + "0 " * 6 + f"{start} 0", f"/proc/{n}/statm": "900 500 100 0 0 0 0"}
        _, s = machine({**pid(5, "a) (b", 100), **pid(6, "<img src=x>", 0), "/proc/7/stat": "", "/proc/self2": ""})
        now = s.processes()
        self.assertEqual(now[5]["name"], "a) (b")
        self.assertEqual(now[5]["memory"], 400 * s.PAGE)
        before = {5: dict(now[5], ticks=0), 6: dict(now[6], start="1", ticks=0)}
        table = s.process_tables(now, before, 1, 2)
        self.assertEqual([(r["name"], r["cpu"]) for r in table["cpu"]], [("a) (b", round(100 * 100 / s.TICKS / 2, 1))])
        self.assertEqual(len(table["memory"]), 2)

    def test_same_names_are_added(self):
        _, s = machine({})
        self.assertEqual(s.top([{"name": "x", "m": 1}, {"name": "x", "m": 2}, {"name": "y", "m": 9}], lambda r: r["m"]), [{"name": "y", "count": 1, "m": 9}, {"name": "x", "count": 2, "m": 3}])

    def test_sockets(self):
        line = 'ESTAB 0 0 10.0.0.2:5 1.1.1.1:443 users:(("a \\"b",pid=9,fd=3)) bbr bytes_sent:10 bytes_received:70'
        local = 'ESTAB 0 0 127.0.0.1:5 127.0.0.1:9 users:(("db",pid=8,fd=3)) bytes_sent:10 bytes_received:70'
        _, s = machine({"/ss.txt": line + "\n" + local + "\nrubbish\n"})
        now = s.socket_bytes(); self.assertEqual(len(now), 1)
        key = next(iter(now)); before = {key: dict(now[key], down=20)}
        self.assertEqual([(r["down"], r["up"]) for r in s.network_table(now, before, 1)], [(50, 0)])
        self.assertEqual(s.network_table(now, {}, 1), [])  # a connection first seen now has not moved anything yet

    def test_sleeping_card_is_left_alone(self):
        base = "/sys/class/drm/card0/device/"
        _, s = machine({base + "vendor": "0x10de\n", base + "power/runtime_status": "suspended\n"})
        g = s.Graphics(); g.nvidia = lambda pci: self.fail("woke the card")
        self.assertEqual(g.read(), [{"name": "NVIDIA", "asleep": True}])

    def test_idle_card_is_let_go(self):
        _, s = machine({}); g = s.Graphics(); released, asked, use = [], [], {"a": 5, "b": 0}
        g.release = lambda: released.append(1); g.nvidia = lambda pci: asked.append(pci) or {"name": pci, "use": use[pci]}
        look = lambda pci, now, can_sleep=True: g.nvidia_unless_idle(pci, can_sleep, now)
        look("a", 0); look("b", 0); look("a", 35); look("b", 35)
        self.assertEqual(released, [])  # b is idle, but a still works
        use["a"] = 0; look("a", 40); look("b", 60); self.assertEqual(released, [])
        look("a", 66); self.assertEqual(len(released), 1)
        before = len(asked); self.assertEqual((look("a", 80)["name"], look("b", 80)["name"], len(asked)), ("a", "b", before))
        use["b"] = 95; self.assertEqual(look("b", 87)["use"], 95)
        before = len(asked); look("a", 67, False); self.assertEqual(len(asked), before + 1)  # one that never sleeps is always asked

    def test_empty_machine(self):
        root, s = machine({}); m = s.Monitor(); m.command("detail 1")
        for _ in range(2): out = m.tick()
        self.assertEqual((out["cpu"]["use"], out["batteries"], out["gpus"], out["detail"]["volumes"]), (0.0, [], [], []))

    def test_talks_and_stops(self):
        env = {k: v for k, v in os.environ.items() if k != "SYSTEM_MONITOR_ROOT"}
        got = subprocess.run([sys.executable, "-I", HERE.parent / "plugin/stats.py"], input=b"nonsense\ninterval x\ndetail 1\n", stdout=subprocess.PIPE, timeout=10, env=env)
        self.assertEqual((got.returncode, got.stdout.count(b"\n")), (0, 1))


if __name__ == "__main__":
    unittest.main()
