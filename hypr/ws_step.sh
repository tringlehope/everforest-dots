#!/usr/bin/env bash
step="${1:-0}"
python3 - "$step" << "PY"
import json, os, subprocess, sys

step = int(sys.argv[1]) if len(sys.argv) > 1 else 0
if step == 0:
    sys.exit(0)

pm_file = os.path.expanduser("~/.local/state/qs-primary-monitor")
pm = open(pm_file).read().strip() if os.path.isfile(pm_file) else ""

ws_id = None
if pm:
    try:
        mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True))
        for m in mons:
            if m.get("name") == pm:
                ws_id = m.get("activeWorkspace", {}).get("id")
                break
    except Exception:
        pass

if ws_id is None:
    try:
        aw = json.loads(subprocess.check_output(["hyprctl", "activeworkspace", "-j"], text=True))
        ws_id = aw.get("id", 1)
    except Exception:
        ws_id = 1

if not isinstance(ws_id, int) or ws_id < 1:
    sys.exit(0)

nxt = max(1, min(9, ws_id + step))
if nxt != ws_id:
    subprocess.run(["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {nxt} }})"], check=False)
PY
