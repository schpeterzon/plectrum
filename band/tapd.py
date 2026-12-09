#!/usr/bin/env python3
"""Optional: tells the desktop *that* you typed, never *what* you typed.

Runs as its own locked-down system service so that your user account does not have to join
the `input` group (which would let every program you run read your keyboard). For each press
it sends one byte to the one user it was installed for:
    0 a key   1 space   2 enter   3 backspace/delete   4 mouse button
"""
import array
import fcntl
import glob
import os
import pwd
import selectors
import socket
import struct
import sys

EVENT = struct.Struct("llHHi")
EV_KEY = 1
KINDS = {57: 1, 28: 2, 96: 2, 14: 3, 111: 3}
MODIFIERS = {29, 42, 54, 56, 97, 100, 125, 126, 58, 69, 70}


def is_input(fd):
    """Keyboards (has A and space) and mice (has a left button)."""
    buf = array.array("B", bytes(96))
    try:
        fcntl.ioctl(fd, 0x80000000 | (96 << 16) | (ord("E") << 8) | (0x20 + EV_KEY), buf)
    except OSError:
        return False

    def has(code):
        return bool(buf[code // 8] >> (code % 8) & 1)
    return (has(30) and has(57)) or has(0x110)


def main():
    # TAP_UID from the unit install.sh writes; TAP_USER from the NixOS module (nix/taps.nix)
    uid = int(os.environ["TAP_UID"]) if os.environ.get("TAP_UID") else pwd.getpwnam(os.environ["TAP_USER"]).pw_uid
    path = sys.argv[1]
    if os.path.exists(path):
        os.unlink(path)
    srv = socket.socket(socket.AF_UNIX)
    srv.bind(path)
    os.chmod(path, 0o666)           # who may connect is decided by the uid check below
    srv.listen(4)
    sel = selectors.DefaultSelector()
    sel.register(srv, selectors.EVENT_READ, "server")
    clients, devices = [], {}

    def rescan():
        for dev in glob.glob("/dev/input/event*"):
            if dev in devices:
                continue
            try:
                fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
            except OSError:
                continue
            if is_input(fd):
                devices[dev] = fd
                sel.register(fd, selectors.EVENT_READ, dev)
            else:
                os.close(fd)
    while True:
        rescan()
        for key, _ in sel.select(timeout=5):
            if key.data == "server":
                c, _ = srv.accept()
                peer = struct.unpack("3i", c.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))[1]
                if peer == uid:
                    c.setblocking(False)
                    clients.append(c)
                else:
                    c.close()
                continue
            try:
                data = os.read(key.fd, EVENT.size * 64)
            except OSError:         # unplugged
                sel.unregister(key.fd)
                os.close(devices.pop(key.data))
                continue
            out = bytearray()
            for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
                _, _, kind, code, value = EVENT.unpack_from(data, i)
                if kind == EV_KEY and value == 1 and code not in MODIFIERS:
                    if code < 0x100:
                        out.append(KINDS.get(code, 0))
                    elif 0x110 <= code <= 0x117:
                        out.append(4)
            for c in list(clients) if out else ():
                try:
                    c.send(out)
                except OSError:
                    clients.remove(c)
                    c.close()


if __name__ == "__main__":
    main()
