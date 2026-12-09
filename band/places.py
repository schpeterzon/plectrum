"""Where things are: osu! installs (Wine, osu-winello, Lutris)."""
import glob
import os

DATA = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")


def osu_installs():
    """Folders that look like an osu! (stable) install."""
    h = os.path.expanduser("~")
    spots = [f"{DATA}/osu-wine/osu!", f"{DATA}/osu-stable", f"{h}/osu!", *glob.glob(f"{h}/.wine/drive_c/users/*/AppData/Local/osu!"), f"{h}/.wine/drive_c/osu!",
             *glob.glob(f"{h}/Games/osu*/drive_c/osu*"), *glob.glob(f"{h}/Games/osu*/drive_c/users/*/AppData/Local/osu!"), *glob.glob(f"{h}/Games/osu*")]
    try:
        with open(f"{DATA}/osuconfig/osupath") as f:
            spots.append(f.read().strip())
    except OSError:
        pass
    return [s for s in dict.fromkeys(spots) if s and os.path.isdir(s)]
