"""The loading screen, the lock screen, the window switcher and the overview wear the skin too, but they run outside the
desktop and may start before the daemon. QML cannot read plain files, so this keeps a small QML file up to date that they
load: `look` (what skin.py made), `set` (the choices they need) and `at` (where the circle stands on each screen).

The login screen (install.sh --login-screen) runs as another user and cannot see your home, and it must not run anything
you can write. So it gets the same three as plain values, and copies of the pictures, in a folder made for that."""
import hashlib
import json
import os
import re
import urllib.parse

PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Worn.qml")
LOGIN = "/var/lib/plectrum/login"
SHOWN = re.compile(r"background|circle|overlay|plain|digit\d")       # what the login screen draws
COPY = re.compile(r"[a-z0-9]+-[0-9a-f]{12}\.[a-z]+")
HEAD = "// Written by band/worn.py whenever the skin or a setting changes.\nimport QtQuick\nQtObject {\n"


class Worn:
    def __init__(self):
        self.parts = {"look": None, "set": {}, "at": {}}
        self.text = ""
        try:                                # where the circle was, until the desktop tells it again
            with open(PATH) as f:
                self.text = f.read()
            at = json.loads(re.search(r"^    readonly property var at: \((.*)\)$", self.text, re.M).group(1))
            self.parts["at"] = {str(k): self.place(*v) for k, v in at.items()}
        except (OSError, ValueError, TypeError, AttributeError):
            pass

    @staticmethod
    def place(x, y, size):
        """The middle of the circle in parts of the screen's width and height, and its size in parts of the height."""
        x, y, size = (float(v) for v in (x, y, size))
        if not (0 <= x <= 1 and 0 <= y <= 1 and 0.05 <= size <= 1):
            raise ValueError("not on the screen")
        return [round(x, 5), round(y, 5), round(size, 5)]

    def tell(self, **parts):
        self.parts.update(parts)
        self.write()

    def stand(self, screen, x, y, size):
        try:
            self.parts["at"] = {**self.parts["at"], str(screen)[:80]: self.place(x, y, size)}
        except (TypeError, ValueError):
            return
        self.write()

    def login(self):
        if not os.access(LOGIN, os.W_OK):
            return
        look, keep = self.parts["look"], set()
        if look:
            pictures = {}
            for key, picture in look["images"].items():
                if not (picture and SHOWN.fullmatch(key)):
                    continue
                source = picture["src"].removeprefix("file://")
                try:
                    with open(source, "rb") as f:
                        data = f.read()
                except OSError:
                    continue
                name = f"{key}-{hashlib.sha256(data).hexdigest()[:12]}{os.path.splitext(source)[1].lower()}"
                if not COPY.fullmatch(name):
                    continue
                if not os.path.exists(os.path.join(LOGIN, name)):
                    self.put(name, data)
                keep.add(name)
                pictures[key] = {"src": name, "w": picture["w"], "h": picture["h"]}
            look = {**{k: look[k] for k in ("custom", "colours", "menu", "circle", "overlayAbove") if k in look}, "images": pictures}
        values = {"look": look, "set": {"h12": bool(self.parts["set"].get("h12"))}, "at": self.parts["at"]}
        self.put("theme.conf", ("[General]\n" + "".join(f"{k}={urllib.parse.quote(json.dumps(v), safe='')}\n" for k, v in values.items())).encode())
        for name in os.listdir(LOGIN):
            if COPY.fullmatch(name) and name not in keep:
                os.remove(os.path.join(LOGIN, name))

    @staticmethod
    def put(name, data):
        path = os.path.join(LOGIN, name)
        with open(path + ".new", "wb") as f:
            f.write(data)
        os.chmod(path + ".new", 0o644)
        os.replace(path + ".new", path)

    def write(self):
        try:
            self.login()
        except (OSError, ValueError, KeyError, TypeError) as e:
            print(f"The login screen: {e!r}")
        text = HEAD + "".join(f"    readonly property var {k}: ({json.dumps(v)})\n" for k, v in self.parts.items()) + "}\n"
        if text == self.text:
            return
        try:
            with open(PATH + ".new", "w") as f:
                f.write(text)
            os.replace(PATH + ".new", PATH)
            self.text = text
        except OSError as e:
            print(f"Worn.qml: {e}")
