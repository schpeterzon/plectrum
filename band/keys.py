"""Alt+Space for Plectrum's search bar: takes it from KRunner (which keeps Alt+F2 and the Search key), and gives it back.

    keys.py take    prints "taken" when KRunner had it
    keys.py give    puts it back on KRunner
"""
import sys

from gi.repository import Gio, GLib

ALT_SPACE = 0x08000000 | 0x20       # Qt::AltModifier | Qt::Key_Space
KRUNNER = ["org.kde.krunner.desktop", "_launch", "", ""]


def call(method, args, signature, reply=None):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    return bus.call_sync("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", method, GLib.Variant(signature, args),
                         GLib.VariantType(reply) if reply else None, Gio.DBusCallFlags.NONE, 3000, None)


def keys():
    return [list(k[0]) for k in call("shortcutKeys", (KRUNNER,), "(as)", "(a(ai))").unpack()[0]]


def put(keys):
    call("setForeignShortcutKeys", (KRUNNER, [(k,) for k in keys]), "(asa(ai))")


def main(what):
    have = keys()
    mine = any(k[0] == ALT_SPACE for k in have)
    if what == "take" and mine:
        put([k for k in have if k[0] != ALT_SPACE])
        print("taken")
    elif what == "give" and not mine:
        put(have + [[ALT_SPACE, 0, 0, 0]])


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except GLib.Error as e:
        sys.exit(f"keys: {e.message}")
