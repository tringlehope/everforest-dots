#!/usr/bin/env python3
import glob, json, os, subprocess, time

PREV_FILE = "/tmp/qs_cpu_prev.json"

def read_cpu_sample():
    with open("/proc/stat", "r") as f:
        parts = f.readline().split()
    vals = [int(x) for x in parts[1:9]]
    idle = vals[3] + vals[4]
    total = sum(vals)
    return total, idle

def get_cpu():
    now = time.time()
    t2, i2 = read_cpu_sample()
    t1 = i1 = None
    try:
        with open(PREV_FILE, "r") as f:
            d = json.load(f)
        if now - d.get("ts", 0) < 3.0:
            t1, i1 = d["t"], d["i"]
    except Exception:
        pass
    if t1 is None:
        t1, i1 = t2, i2
        time.sleep(0.08)
        t2, i2 = read_cpu_sample()
    try:
        with open(PREV_FILE, "w") as f:
            json.dump({"ts": time.time(), "t": t2, "i": i2}, f)
    except Exception:
        pass
    dt = t2 - t1
    di = i2 - i1
    if dt <= 0:
        return "0%"
    pct = round(100.0 * (dt - di) / dt)
    return f"{max(0, min(100, pct))}%"

def get_ram():
    info = {}
    with open("/proc/meminfo", "r") as f:
        for line in f:
            k, v = line.split(":", 1)
            info[k] = int(v.strip().split()[0])
    used_gb = (info["MemTotal"] - info.get("MemAvailable", info.get("MemFree", 0))) / 1048576.0
    return f"{used_gb:.1f}".replace(".", ",") + " GB"

def get_gpu():
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=utilization.gpu", "--format=csv,noheader,nounits"],
            stderr=subprocess.DEVNULL, timeout=0.45, text=True
        ).strip()
        first = out.splitlines()[0].strip()
        if first.isdigit():
            return f"{int(first)}%"
    except Exception:
        pass
    for p in sorted(glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")):
        try:
            with open(p, "r") as f:
                val = f.read().strip()
            if val.isdigit():
                return f"{int(val)}%"
        except Exception:
            pass
    return "--"

print(json.dumps({"ram": get_ram(), "cpu": get_cpu(), "gpu": get_gpu()}, ensure_ascii=False))
