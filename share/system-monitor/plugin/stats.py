#!/usr/bin/env python3
"""Reads the system's own counters and prints one JSON object per line, for Service.qml. Python's standard library only.

Commands on standard input, one per line:  detail 0|1   gpu 0|1   interval SECONDS
Nothing here needs root, and nothing here uses the network.
"""
import ctypes, glob, json, os, re, select, subprocess, sys, time

PAGE = os.sysconf("SC_PAGE_SIZE")
TICKS = os.sysconf("SC_CLK_TCK")
ROOT = os.environ.get("SYSTEM_MONITOR_ROOT", "")  # another folder with proc and sys in it, for the tests
REMOTE = {"nfs", "nfs4", "cifs", "smb3", "9p", "ceph", "glusterfs", "davfs", "afs"}  # asking these for space can hang
LOCAL = {"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "zfs", "bcachefs", "vfat", "exfat", "ntfs", "ntfs3", "jfs", "reiserfs"}


def read(path, default=""):
    try:
        with open(ROOT + path, errors="replace") as file:
            return file.read()
    except (OSError, ValueError):
        return default


def number(path, default=None):
    try:
        return int(read(path).strip())
    except ValueError:
        return default


def names(path):
    try:
        return sorted(os.listdir(ROOT + path))
    except OSError:
        return []


def pct(part, whole):
    return round(max(0.0, min(100.0, 100 * part / whole)), 1) if whole > 0 else 0.0


# --- the cheap numbers, read on every tick ----------------------------------------

def cpu_times():
    out = {}
    for line in read("/proc/stat").splitlines():
        if line.startswith("cpu"):
            name, *values = line.split()
            out[name] = [int(v) for v in values[:8]] + [0] * (8 - len(values[:8]))
    return out


def cpu_shares(now, before):
    """user, nice, system, idle, iowait, irq, softirq, steal"""
    d = [max(0, a - b) for a, b in zip(now, before)]
    total = sum(d)
    return {"use": pct(total - d[3] - d[4], total), "user": pct(d[0], total), "nice": pct(d[1], total), "system": pct(d[2], total),
            "iowait": pct(d[4], total), "other": pct(d[5] + d[6] + d[7], total)}


def cpu_mhz():
    values = [number(p + "/cpufreq/scaling_cur_freq") for p in (f"/sys/devices/system/cpu/{n}" for n in names("/sys/devices/system/cpu") if re.fullmatch(r"cpu\d+", n))]
    values = [v / 1000 for v in values if v]
    if not values:
        values = [float(v) for v in re.findall(r"^cpu MHz\s*: ([\d.]+)", read("/proc/cpuinfo"), re.M)]
    return {"now": round(sum(values) / len(values)), "top": round(max(values))} if values else None


def memory():
    kb = {k: int(v) * 1024 for k, v in re.findall(r"^(\w+):\s+(\d+)", read("/proc/meminfo"), re.M)}
    total, free = kb.get("MemTotal", 0), kb.get("MemAvailable", 0)
    cache = kb.get("Cached", 0) + kb.get("SReclaimable", 0) - kb.get("Shmem", 0)
    swap = kb.get("SwapTotal", 0)
    pressure = re.search(r"some avg10=([\d.]+)", read("/proc/pressure/memory"))
    zram = [read(f"/sys/block/{b}/mm_stat").split() for b in names("/sys/block") if b.startswith("zram")]
    zram = [[int(x) for x in z[:3]] for z in zram if len(z) >= 3]
    return {"total": total, "used": max(0, total - free), "available": free, "free": kb.get("MemFree", 0), "cache": max(0, cache), "buffers": kb.get("Buffers", 0),
            "shared": kb.get("Shmem", 0), "use": pct(total - free, total), "pressure": float(pressure[1]) if pressure else None,
            "swapTotal": swap, "swapUsed": swap - kb.get("SwapFree", 0), "swapUse": pct(swap - kb.get("SwapFree", 0), swap),
            "squeezed": {"from": sum(z[0] for z in zram), "to": sum(z[2] for z in zram)} if any(z[0] for z in zram) else None}


def default_route():
    for line in read("/proc/net/route").splitlines()[1:]:
        f = line.split()
        if len(f) > 3 and f[1] == "00000000" and int(f[3], 16) & 2:
            return f[0], ".".join(str(b) for b in int(f[2], 16).to_bytes(4, "little"))
    return "", ""


def net_counters():
    out = {}
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, _, rest = line.partition(":")
        f = rest.split()
        if len(f) >= 16:
            out[name.strip()] = {"down": int(f[0]), "up": int(f[8]), "errors": int(f[2]) + int(f[10]), "drops": int(f[3]) + int(f[11])}
    return out


def real_interfaces(counters, route):
    """The hardware ones; a tunnel or a container's bridge would count the same bytes twice."""
    real = [n for n in counters if os.path.exists(f"{ROOT}/sys/class/net/{n}/device")]
    return real or [n for n in counters if n == route]


def disk_counters():
    out = {}
    real = [b for b in names("/sys/block") if not b.startswith(("sr", "fd")) and os.path.exists(f"{ROOT}/sys/block/{b}/device")]
    for line in read("/proc/diskstats").splitlines():
        f = line.split()
        if len(f) > 12 and f[2] in real:
            out[f[2]] = {"read": int(f[5]) * 512, "write": int(f[9]) * 512, "busy": int(f[12])}
    return out


CPU_CHIPS = ("coretemp", "k10temp", "zenpower", "cpu_thermal", "x86_pkg_temp", "acpitz")
CPU_LABELS = ("Package id 0", "Tctl", "Tdie")


def chips():
    return [(read(f"/sys/class/hwmon/{h}/name").strip(), f"/sys/class/hwmon/{h}") for h in names("/sys/class/hwmon")]


class Sensors:
    """The CPU's temperature and the fans on every tick; everything the machine reports when somebody looks."""

    def __init__(self):
        found = chips()
        self.cpu = None
        for wanted in CPU_CHIPS:
            for name, path in found:
                if name != wanted or self.cpu:
                    continue
                inputs = sorted(n for n in names(path) if re.fullmatch(r"temp\d+_input", n))
                labels = {n: read(f"{path}/{n[:-6]}_label").strip() for n in inputs}
                best = next((n for n in inputs if labels[n] in CPU_LABELS), inputs[0] if inputs else None)
                if best and number(f"{path}/{best}"):
                    self.cpu = f"{path}/{best}"
        self.fans = [f"{path}/{n}" for _, path in found for n in names(path) if re.fullmatch(r"fan\d+_input", n)]

    def quick(self):
        heat = number(self.cpu) if self.cpu else None
        return {"cpu": round(heat / 1000, 1) if heat else None, "fans": [v for v in (number(f) for f in self.fans) if v is not None]}

    def all(self):
        kinds = {"temp": ("temperature", 1000), "fan": ("fan", 1), "power": ("power", 1e6), "in": ("voltage", 1000), "curr": ("current", 1000)}
        out = []
        for name, path in chips():
            for entry in names(path):
                match = re.fullmatch(r"(temp|fan|power|in|curr)(\d+)_(input|average)", entry)
                value = number(f"{path}/{entry}") if match else None
                if value is None or (match[1] != "fan" and value <= 0):
                    continue
                kind, scale = kinds[match[1]]
                if kind == "temperature" and value > 150000:
                    continue  # an unconnected probe
                label = read(f"{path}/{match[1]}{match[2]}_label").strip()
                out.append({"kind": kind, "chip": name[:40], "label": label[:40], "index": int(match[2]), "value": round(value / scale, 2)})
        return out[:80]


# --- graphics -------------------------------------------------------------------

class NvidiaUse(ctypes.Structure):
    _fields_ = [("gpu", ctypes.c_uint), ("memory", ctypes.c_uint)]


class NvidiaMemory(ctypes.Structure):
    _fields_ = [("total", ctypes.c_ulonglong), ("free", ctypes.c_ulonglong), ("used", ctypes.c_ulonglong)]


class Graphics:
    """NVIDIA through the driver's own library, AMD and Intel through /sys. A sleeping card is never woken."""

    IDLE, PAUSE = 30, 20  # seconds without work before a card is let go, and how long it is then left alone

    def __init__(self):
        self.lib = None
        self.cards, self.quiet_until = {}, 0

    def nvidia_unless_idle(self, pci, can_sleep, now=None):
        """An open library keeps every card awake, so when none works, those that may sleep get the chance to."""
        if not can_sleep:
            return self.nvidia(pci)
        now = time.monotonic() if now is None else now
        card = self.cards.setdefault(pci, {"busy": now, "last": None})
        if now < self.quiet_until and card["last"]:
            return card["last"]
        card["last"] = found = self.nvidia(pci)
        if not found or found.get("use"):
            card["busy"] = now
        elif all(now - other["busy"] >= self.IDLE for other in self.cards.values()):
            self.release()
            self.quiet_until = now + self.PAUSE
            for other in self.cards.values(): other["busy"] = self.quiet_until
        return found

    def nvidia(self, pci):
        try:
            if not self.lib:
                lib = ctypes.CDLL("libnvidia-ml.so.1")
                if lib.nvmlInit_v2() != 0:
                    return None
                self.lib = lib
            lib, card = self.lib, ctypes.c_void_p()
            if lib.nvmlDeviceGetHandleByPciBusId_v2(pci.encode(), ctypes.byref(card)) != 0:
                return None
            use, mem, num, text = NvidiaUse(), NvidiaMemory(), ctypes.c_uint(), ctypes.create_string_buffer(96)
            out = {"name": "NVIDIA"}
            if lib.nvmlDeviceGetName(card, text, 96) == 0: out["name"] = text.value.decode(errors="replace")
            if lib.nvmlDeviceGetUtilizationRates(card, ctypes.byref(use)) == 0: out["use"] = use.gpu
            if lib.nvmlDeviceGetMemoryInfo(card, ctypes.byref(mem)) == 0: out.update(memTotal=mem.total, memUsed=mem.used)
            if lib.nvmlDeviceGetTemperature(card, 0, ctypes.byref(num)) == 0: out["temperature"] = num.value
            if lib.nvmlDeviceGetPowerUsage(card, ctypes.byref(num)) == 0: out["power"] = round(num.value / 1000, 1)
            if lib.nvmlDeviceGetClockInfo(card, 0, ctypes.byref(num)) == 0: out["mhz"] = num.value
            return out
        except (OSError, AttributeError):
            return None

    def release(self):
        """An open library keeps a laptop's second card awake."""
        if self.lib:
            self.lib.nvmlShutdown()
            self.lib = None

    def read(self):
        out, nvidia_seen = [], False
        for card in names("/sys/class/drm"):
            base = f"/sys/class/drm/{card}/device"
            if not re.fullmatch(r"card\d+", card) or not os.path.exists(ROOT + base + "/vendor"):
                continue
            vendor, pci = read(base + "/vendor").strip(), os.path.basename(os.path.realpath(ROOT + base))
            if read(base + "/power/runtime_status").strip() == "suspended":
                out.append({"name": {"0x10de": "NVIDIA", "0x1002": "AMD", "0x8086": "Intel"}.get(vendor, "GPU"), "asleep": True})
            elif vendor == "0x10de":
                nvidia_seen, found = True, self.nvidia_unless_idle(pci, read(base + "/power/control").strip() == "auto")
                if found: out.append(found)
            elif vendor == "0x1002":
                hwmon = next((f"{base}/hwmon/{h}" for h in names(base + "/hwmon")), "")
                heat, power = number(hwmon + "/temp1_input"), number(hwmon + "/power1_average") or number(hwmon + "/power1_input")
                hz = number(hwmon + "/freq1_input")
                out.append({"name": "AMD Radeon", "use": number(base + "/gpu_busy_percent"), "memTotal": number(base + "/mem_info_vram_total"), "memUsed": number(base + "/mem_info_vram_used"),
                            "temperature": heat and round(heat / 1000), "power": power and round(power / 1e6, 1), "mhz": hz and round(hz / 1e6)})
            elif vendor == "0x8086":
                mhz = number(f"/sys/class/drm/{card}/gt_cur_freq_mhz")
                if mhz is None: mhz = number(base + "/tile0/gt0/freq0/cur_freq")
                out.append({"name": "Intel", "mhz": mhz})
        if not nvidia_seen:
            self.release()
        return [{k: v for k, v in gpu.items() if v is not None} for gpu in out]


# --- power ------------------------------------------------------------------------

def batteries():
    out = []
    for name in names("/sys/class/power_supply"):
        base = f"/sys/class/power_supply/{name}"
        if read(base + "/type").strip() != "Battery" or read(base + "/present", "1").strip() == "0":
            continue
        level = number(base + "/capacity")
        if level is None:
            continue
        row = {"name": (read(base + "/model_name").strip() or name)[:60], "level": max(0, min(100, level)), "status": read(base + "/status").strip()[:30],
               "device": read(base + "/scope").strip() == "Device"}
        volts = (number(base + "/voltage_now") or 0) / 1e6
        def amount(what):
            energy, charge = number(f"{base}/energy_{what}"), number(f"{base}/charge_{what}")
            design = (number(base + "/voltage_min_design") or 0) / 1e6 or volts
            return energy / 1e6 if energy is not None else charge / 1e6 * design if charge is not None else None
        now, full, new = amount("now"), amount("full"), amount("full_design")
        watts = number(base + "/power_now")
        amps = number(base + "/current_now")
        watts = abs(watts) / 1e6 if watts is not None else abs(amps) / 1e6 * volts if amps is not None else None
        if watts is not None: row["watts"] = round(watts, 1)
        if full and new: row["health"] = pct(full, new)
        if now is not None and full: row.update(now=round(now, 1), full=round(full, 1))
        if number(base + "/cycle_count"): row["cycles"] = number(base + "/cycle_count")
        if watts and watts > 0.3 and now is not None and full:
            hours = now / watts if row["status"] == "Discharging" else (full - now) / watts if row["status"] == "Charging" else None
            if hours is not None and 0 < hours < 100: row["minutes"] = round(hours * 60)
        out.append(row)
    return sorted(out, key=lambda b: b["device"])


# --- the dear ones, read only while somebody looks ----------------------------------

def processes():
    """pid -> name, clock ticks, private memory, bytes read and written. Other users' disk use stays unknown."""
    out = {}
    for pid in names("/proc"):
        if not pid.isdigit():
            continue
        stat = read(f"/proc/{pid}/stat")
        if ")" not in stat:
            continue
        name, fields = stat[stat.index("(") + 1:stat.rindex(")")], stat[stat.rindex(")") + 2:].split()
        statm = read(f"/proc/{pid}/statm").split()
        io = dict(re.findall(r"^(read_bytes|write_bytes): (\d+)", read(f"/proc/{pid}/io"), re.M))
        out[int(pid)] = {"name": name[:60], "ticks": int(fields[11]) + int(fields[12]), "start": fields[19],
                         "memory": max(0, int(statm[1]) - int(statm[2])) * PAGE if len(statm) > 2 else 0,
                         "read": int(io.get("read_bytes", 0)), "write": int(io.get("write_bytes", 0))}
    return out


def socket_bytes():
    """(pid, socket) -> name and TCP bytes, for the user's own programs. The kernel keeps no such count for UDP."""
    if ROOT:
        text = read("/ss.txt")
    else:
        try:
            text = subprocess.run(["ss", "-tinpHO"], capture_output=True, text=True, timeout=1, errors="replace").stdout
        except (OSError, subprocess.SubprocessError):
            return {}
    out = {}
    for line in text.splitlines():
        owner = re.search(r'users:\(\("((?:[^"\\]|\\.)*)",pid=(\d+)', line)
        ends = line.split()[3:5]
        if not owner or len(ends) < 2 or re.match(r"(127\.|\[::1\]|\[::ffff:127\.)", ends[1]):
            continue
        got, sent = re.search(r"\bbytes_received:(\d+)", line), re.search(r"\bbytes_sent:(\d+)", line)
        out[(int(owner[2]), *ends)] = {"name": owner[1][:60], "down": int(got[1]) if got else 0, "up": int(sent[1]) if sent else 0}
    return out


def top(rows, key, count=5, least=0):
    """Programs with the same name together, largest first."""
    sums = {}
    for row in rows:
        one = sums.setdefault(row["name"], {"name": row["name"], "count": 0})
        one["count"] += 1
        for k, v in row.items():
            if k != "name": one[k] = one.get(k, 0) + v
    return sorted((s for s in sums.values() if key(s) > least), key=key, reverse=True)[:count]


def process_tables(now, before, seconds, cores):
    rows = []
    for pid, p in now.items():
        old = before.get(pid)
        same = old and old["start"] == p["start"]
        rows.append({"name": p["name"], "cpu": 100 * max(0, p["ticks"] - old["ticks"]) / TICKS / seconds / cores if same else 0, "memory": p["memory"],
                     "read": max(0, p["read"] - old["read"]) / seconds if same else 0, "write": max(0, p["write"] - old["write"]) / seconds if same else 0})
    tidy = lambda table, *keep: [{"name": r["name"], "count": r["count"], **{k: round(r[k], 1) for k in keep}} for r in table]
    return {"cpu": tidy(top(rows, lambda r: r["cpu"], least=0.04), "cpu"), "memory": tidy(top(rows, lambda r: r["memory"]), "memory"),
            "disk": tidy(top(rows, lambda r: r["read"] + r["write"], least=1), "read", "write")}


def network_table(now, before, seconds):
    rows = []
    for key, s in now.items():
        old = before.get(key, {"down": s["down"], "up": s["up"]})
        rows.append({"name": s["name"], "down": max(0, s["down"] - old["down"]) / seconds, "up": max(0, s["up"] - old["up"]) / seconds})
    return [{"name": r["name"], "down": round(r["down"]), "up": round(r["up"])} for r in top(rows, lambda r: r["down"] + r["up"], least=1)]


def unescape(text):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), text)


def volumes():
    out, seen = [], set()
    for line in read("/proc/self/mounts").splitlines():
        device, point, kind = (line.split() + ["", "", ""])[:3]
        if kind not in LOCAL or kind in REMOTE or device in seen:
            continue
        point = unescape(point)
        try:
            space = os.statvfs(ROOT + point)
        except OSError:
            continue
        total = space.f_blocks * space.f_frsize
        if total < 64 * 1024 * 1024:
            continue
        seen.add(device)
        free = space.f_bavail * space.f_frsize
        out.append({"point": point[:120], "total": total, "free": free, "use": pct(total - free, total)})
    return sorted(out, key=lambda v: (v["point"] != "/", v["point"]))[:12]


def addresses():
    if ROOT:
        text = read("/ip.json") or "[]"
    else:
        try:
            text = subprocess.run(["ip", "-j", "addr"], capture_output=True, text=True, timeout=1).stdout
        except (OSError, subprocess.SubprocessError):
            return {}
    try:
        return {i["ifname"]: [a["local"] for a in i.get("addr_info", []) if a.get("scope") == "global" and not a.get("temporary")][:3] for i in json.loads(text)}
    except (ValueError, KeyError, TypeError):
        return {}


def interfaces(rates, route):
    where, signal = addresses(), {}
    for line in read("/proc/net/wireless").splitlines()[2:]:
        f = line.replace(".", "").split()
        if len(f) > 3: signal[f[0].rstrip(":")] = int(f[3])
    out = []
    for name, r in rates.items():
        if name == "lo" or read(f"/sys/class/net/{name}/operstate").strip() == "down":
            continue
        kind = "wifi" if os.path.exists(f"{ROOT}/sys/class/net/{name}/wireless") else "wired" if os.path.exists(f"{ROOT}/sys/class/net/{name}/device") else "virtual"
        speed = number(f"/sys/class/net/{name}/speed")
        row = {"name": name[:20], "kind": kind, "main": name == route, "addresses": where.get(name, []), **r}
        if speed and speed > 0 and kind == "wired": row["speed"] = speed
        if name in signal: row["signal"] = signal[name]
        out.append(row)
    return sorted(out, key=lambda i: (not i["main"], i["kind"] == "virtual", i["name"]))[:8]


# --- one tick -----------------------------------------------------------------------

class Monitor:
    def __init__(self):
        self.sensors, self.graphics = Sensors(), Graphics()
        self.detail = self.gpu = False
        self.at, self.cpu, self.net, self.disk = time.monotonic(), cpu_times(), net_counters(), disk_counters()
        self.started = {n: dict(c) for n, c in self.net.items()}
        self.procs = self.sockets = None
        self.dear_at = 0

    def tick(self):
        at, cpu, net, disk = time.monotonic(), cpu_times(), net_counters(), disk_counters()
        seconds = max(0.05, at - self.at)
        route, gateway = default_route()
        cores = sorted((k for k in cpu if k != "cpu" and k in self.cpu), key=lambda k: int(k[3:]))
        out = {"cpu": cpu_shares(cpu.get("cpu", [0] * 8), self.cpu.get("cpu", [0] * 8)), "memory": memory()}
        out["cpu"]["cores"] = [cpu_shares(cpu[k], self.cpu[k])["use"] for k in cores]
        out["cpu"]["mhz"] = cpu_mhz()
        load = read("/proc/loadavg").split()
        out["cpu"]["load"] = [float(x) for x in load[:3]]
        out["cpu"]["uptime"] = int(float((read("/proc/uptime") or "0").split()[0]))
        rates = {}
        for name, c in net.items():
            old = self.net.get(name, c)
            rates[name] = {"down": round(max(0, c["down"] - old["down"]) / seconds), "up": round(max(0, c["up"] - old["up"]) / seconds),
                           "downTotal": c["down"], "upTotal": c["up"], "errors": c["errors"], "drops": c["drops"]}
        real = real_interfaces(net, route)
        out["network"] = {"down": sum(rates[n]["down"] for n in real), "up": sum(rates[n]["up"] for n in real), "route": route, "gateway": gateway,
                          "downTotal": sum(rates[n]["downTotal"] for n in real), "upTotal": sum(rates[n]["upTotal"] for n in real)}
        drives = [{"name": n, "read": round(max(0, c["read"] - self.disk.get(n, c)["read"]) / seconds), "write": round(max(0, c["write"] - self.disk.get(n, c)["write"]) / seconds),
                   "busy": pct(c["busy"] - self.disk.get(n, c)["busy"], seconds * 1000)} for n, c in disk.items()]
        root = os.statvfs(ROOT + "/")
        whole = root.f_blocks * root.f_frsize
        out["disk"] = {"read": sum(d["read"] for d in drives), "write": sum(d["write"] for d in drives), "drives": drives[:12],
                       "use": pct(whole - root.f_bavail * root.f_frsize, whole), "free": root.f_bavail * root.f_frsize}
        out["sensors"], out["batteries"] = self.sensors.quick(), batteries()
        if self.detail or self.gpu:
            out["gpus"] = self.graphics.read()
        else:
            self.graphics.release()
        if self.detail:
            out["detail"] = self.look(rates, route, len(cores) or 1)
        self.at, self.cpu, self.net, self.disk = at, cpu, net, disk
        return out

    def look(self, rates, route, cores):
        procs, sockets, at = processes(), socket_bytes(), time.monotonic()
        seconds = max(0.05, at - self.dear_at)
        first = self.procs is None
        tables = process_tables(procs, {} if first else self.procs, seconds, cores)
        tables["network"] = network_table(sockets, {} if first else self.sockets, seconds)
        self.procs, self.sockets, self.dear_at = procs, sockets, at
        # Without an earlier look there is nothing to compare with yet.
        return {"measured": not first, "top": tables, "processes": len(procs), "volumes": volumes(), "interfaces": interfaces(rates, route), "sensors": self.sensors.all()}

    def command(self, line):
        """True when the next numbers are wanted at once."""
        word, _, value = line.partition(" ")
        if word == "detail":
            self.detail = value == "1"
            self.procs = None
            return self.detail
        if word == "gpu":
            self.gpu = value == "1"
        return False


def main():
    interval, monitor, pending = 2.0, Monitor(), b""
    wake = time.monotonic() + 0.4
    while True:
        ready, _, _ = select.select([0], [], [], max(0, wake - time.monotonic()))
        soon = False
        if ready:
            data = os.read(0, 4096)
            if not data:
                return  # the shell went away
            *lines, pending = (pending + data).split(b"\n")
            for line in lines:
                text = line.decode(errors="replace").strip()
                if text.startswith("interval "):
                    try: interval = max(1.0, min(30.0, float(text[9:])))
                    except ValueError: pass
                else:
                    soon = monitor.command(text) or soon
            if not soon:
                continue
        print(json.dumps(monitor.tick(), separators=(",", ":")), flush=True)
        # The second look follows quickly, so the lists of programs fill at once.
        fast = monitor.detail and soon
        wake = time.monotonic() + (0.6 if fast else interval)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
