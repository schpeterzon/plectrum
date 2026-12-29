"""KDE's apps in osu!lazer's shapes: is Union there to draw them, and does our style still find KDE's own? (apply.sh writes it.)"""
import os
import re

DATA = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")


def there():
    """Union, the style engine of Plasma 6.7 and later, with the Breeze ours lies on. The same places as union_breeze in lib.sh."""
    dirs = ["/run/current-system/sw/share", *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"), "/usr/share"]
    return any(os.path.isfile(os.path.join(d, "union", f)) for d in dirs if d for f in ("styles/breeze/contents/css/style.css", "css/styles/breeze/style.css"))


def stale():
    """An update of Plasma can move KDE's style, and without it Union draws no shapes at all. True: apply.sh has to look again."""
    ours = [d for d in ("styles/plectrum", "css/styles/breeze") if os.path.isfile(os.path.join(DATA, "union", d, "plectrum"))]
    for d in ours:
        try:
            with open(os.path.join(DATA, "union", d, "contents/css/style.css" if d == "styles/plectrum" else "style.css"), encoding="utf-8") as f:
                if not all(os.path.isfile(p) for p in re.findall(r'@import "(/[^"]+)"', f.read())):
                    return True
        except OSError:
            return True
    return not ours and there()
