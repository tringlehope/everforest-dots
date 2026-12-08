#!/usr/bin/env python3
import fcntl, glob, os, select, signal, struct, subprocess, time

EVIOCGRAB = 0x40044590
UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_SET_RELBIT = 0x40045566
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502

EV_SYN, EV_KEY, EV_REL = 0, 1, 2
REL_WHEEL, REL_WHEEL_HI_RES = 8, 11
BTN_SIDE, BTN_EXTRA = 275, 276
KEY_LEFTMETA = 125
FMT = "qqHHi"
SZ = struct.calcsize(FMT)

def make_uinput(name, vid, pid, rels, keys):
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_SYN)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    if rels:
        fcntl.ioctl(fd, UI_SET_EVBIT, EV_REL)
        for r in rels:
            fcntl.ioctl(fd, UI_SET_RELBIT, r)
    for k in keys:
        fcntl.ioctl(fd, UI_SET_KEYBIT, k)
    uidev = struct.pack("80sHHHHi" + "i" * 256, name.encode(), 0x03, vid, pid, 1, 0, *([0] * 256))
    os.write(fd, uidev)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    return fd

def emit(fd, t, c, v):
    os.write(fd, struct.pack(FMT, 0, 0, t, c, v))

def find_mouse_dev():
    for pat in ("/dev/input/by-id/*Razer*event-mouse", "/dev/input/by-id/*event-mouse"):
        for p in sorted(glob.glob(pat)):
            if os.path.exists(p):
                return os.path.realpath(p)
    return "/dev/input/event2"

running = True
def stop(*_):
    global running
    running = False

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

dev_path = find_mouse_dev()
print("Opened:", dev_path, flush=True)
src_fd = os.open(dev_path, os.O_RDONLY | os.O_NONBLOCK)
vmouse = make_uinput("qs-virtual-mouse", 0x1532, 0x0099, range(0, 16), [272, 273, 274, 277, 278, 279])
vkbd = make_uinput("qs-virtual-kbd", 0x0001, 0x0001, [], range(1, 128))
time.sleep(0.3)
fcntl.ioctl(src_fd, EVIOCGRAB, 1)

q = chr(39)
m4_down = False
m5_down = False
try:
    while running:
        r, _, _ = select.select([src_fd], [], [], 1.0)
        if not r:
            continue
        data = os.read(src_fd, SZ * 32)
        for i in range(0, len(data) - SZ + 1, SZ):
            _, _, t, c, v = struct.unpack(FMT, data[i:i+SZ])
            if t == EV_KEY and c == BTN_SIDE:
                m4_down = (v != 0)
                emit(vkbd, EV_KEY, KEY_LEFTMETA, 1 if m4_down else 0)
                emit(vkbd, EV_SYN, 0, 0)
            elif t == EV_KEY and c == BTN_EXTRA:
                m5_down = (v != 0)
            elif m5_down and t == EV_REL and c in (REL_WHEEL, REL_WHEEL_HI_RES):
                if c == REL_WHEEL and v != 0:
                    step = 320 if v > 0 else -320
                    cmd = f"hl.dispatch(hl.dsp.layout({q}move {step}{q}))"
                    subprocess.Popen(["hyprctl", "eval", cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                emit(vmouse, t, c, v)
finally:
    if m4_down:
        try:
            emit(vkbd, EV_KEY, KEY_LEFTMETA, 0)
            emit(vkbd, EV_SYN, 0, 0)
        except Exception:
            pass
    try: fcntl.ioctl(src_fd, EVIOCGRAB, 0)
    except Exception: pass
    for fd in (vmouse, vkbd):
        try: fcntl.ioctl(fd, UI_DEV_DESTROY)
        except Exception: pass
        os.close(fd)
    os.close(src_fd)
