#!/usr/bin/env bash
# osu!lazer: installs ppy's own build if there is none, and brings the one there is up to date.
# install.sh runs this (not with --no-osu); `plectrum osu` runs it any time. It never stops an install:
# without a network, or for an osu! from the system's packages, it says what to do instead.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")"
. ./lib.sh
APP="$HOME/Applications/osu.AppImage"           # where Plectrum puts it: the usual place for AppImages
DESK="$DATA/applications/osu-lazer.desktop"
export LC_ALL=C

newest() {      # the newest release, as 2026.1117.0 (GitHub sends /releases/latest on to its tag)
    local u
    u=$(curl -fsSLI -o /dev/null -w '%{url_effective}' --max-time 20 https://github.com/ppy/osu/releases/latest 2>/dev/null) || return 1
    u=${u##*/}; u=${u%-lazer}
    case $u in [0-9]*.[0-9]*.[0-9]*) echo "$u" ;; *) return 1 ;; esac
}
older() { [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }       # is $1 older than $2

carried() {     # the version inside an osu! AppImage, read from it without starting the game
    local t v
    t=$(mktemp -d)
    (cd "$t" && "$1" --appimage-extract usr/bin/sq.version >/dev/null 2>&1)
    v=$(sed -n 's:.*<version>\(.*\)</version>.*:\1:p' "$t/squashfs-root/usr/bin/sq.version" 2>/dev/null)
    grep -qs '<id>osulazer</id>' "$t/squashfs-root/usr/bin/sq.version" || v=
    rm -rf "$t"
    [ -n "$v" ] && echo "${v%-lazer}"
}

found() {       # an osu! AppImage already on this computer: Plectrum's, one a launcher entry starts, or one in the usual folders
    local f
    {
        echo "$APP"
        grep -hs '^Exec=' "$DATA"/applications/*.desktop | grep -io '/[^" =]*osu[^" ]*\.appimage' || true
        ls -d "$HOME"/{Applications,AppImages,.local/bin,Games,Downloads,Desktop}/[oO][sS][uU]*.[aA]pp[iI]mage 2>/dev/null || true
    } | while read -r f; do [ -f "$f" ] && echo "$f"; done | awk '!seen[$0]++'
}

fetch() {       # fetch VERSION FILE: ppy's AppImage of that version, checked, then moved into place
    local part="$2.part"
    mkdir -p "$(dirname "$2")"
    say "Downloading osu!lazer $1 from ppy's GitHub (about 190 MB)"
    curl -fL --retry 2 --progress-bar -o "$part" "https://github.com/ppy/osu/releases/download/$1-lazer/osu.AppImage" || { rm -f "$part"; return 1; }
    chmod +x "$part"
    [ "$(carried "$part")" = "$1" ] || { rm -f "$part"; say "That download was not osu!lazer $1, so nothing changed."; return 1; }
    mv -f "$part" "$2"
}

entry() {       # a launcher entry and icon for Plectrum's copy, taken from the AppImage itself
    local t f size
    t=$(mktemp -d)
    (cd "$t" && "$APP" --appimage-extract 'usr/share/icons/hicolor/*/apps/osu.png' >/dev/null 2>&1)
    for f in "$t"/squashfs-root/usr/share/icons/hicolor/*/apps/osu.png; do
        [ -f "$f" ] || continue
        size=$(basename "$(dirname "$(dirname "$f")")")
        mkdir -p "$DATA/icons/hicolor/$size/apps" && cp "$f" "$DATA/icons/hicolor/$size/apps/osu-lazer.png"
    done
    rm -rf "$t"
    mkdir -p "$(dirname "$DESK")"
    cat >"$DESK" <<EOF
[Desktop Entry]
Type=Application
Name=osu!
GenericName=Rhythm game
Comment=A free-to-win rhythm game. Rhythm is just a *click* away!
Icon=osu-lazer
Exec="$APP" %u
Terminal=false
Categories=Game;
MimeType=application/x-osu-beatmap-archive;application/x-osu-beatmap;application/x-osu-replay;application/x-osu-skin-archive;x-scheme-handler/osu;
StartupWMClass=osu!
SingleMainWindow=true
X-Plectrum-Installed=true
EOF
    update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
    gtk-update-icon-cache -q -t "$DATA/icons/hicolor" >/dev/null 2>&1 || true
}

new=$(newest) || new=

# 1. the Flatpak (Flathub's sh.ppy.osu): Flatpak updates it
if have flatpak && flatpak info sh.ppy.osu >/dev/null 2>&1; then
    v=$(flatpak info sh.ppy.osu 2>/dev/null | awk -F': *' '/^ *Version:/{print $2; exit}'); v=${v%-lazer}
    if [ -n "$new" ] && [ -n "$v" ] && ! older "$v" "$new"; then say "osu!lazer $v (Flatpak) is up to date."; exit 0; fi
    say "Updating osu!lazer${v:+ $v} (Flatpak)"
    flatpak update -y --noninteractive sh.ppy.osu >/dev/null 2>&1 || say "Flatpak could not update osu!lazer. Try: flatpak update sh.ppy.osu"
    exit 0
fi

# 2. osu! from the system's packages (AUR, nixpkgs, …): that package manager updates it
for c in osu-lazer 'osu!'; do
    p=$(command -v "$c" 2>/dev/null) || continue
    case $(readlink -f "$p") in "$HOME"/*) continue ;; esac
    v= how="your package manager"
    if have pacman && q=$(pacman -Qo "$p" 2>/dev/null); then v=$(awk '{print $NF}' <<<"$q"); v=${v%%-*}; how="your package manager (it is ${q##*owned by })"
    elif [ -e /etc/NIXOS ]; then how="nixos-rebuild (after updating nixpkgs)"; fi
    if [ -n "$v" ] && [ -n "$new" ] && older "$v" "$new"; then say "osu!lazer $v is installed, and $new is out. Update it with $how."
    else say "osu!lazer${v:+ $v} comes from the system's packages. Update it with $how."; fi
    exit 0
done

# 3. an AppImage: replaced by ppy's newest
mapfile -t apps < <(found)
for f in "${apps[@]}"; do
    v=$(carried "$f") || continue
    if [ -z "$new" ]; then say "osu!lazer $v is at $f. GitHub could not be reached to look for a newer one."; exit 0; fi
    if ! older "$v" "$new"; then say "osu!lazer $v is up to date ($f)."
    elif [ ! -w "$f" ]; then say "osu!lazer $v at $f is out of date ($new is out), and Plectrum cannot write there."
    else fetch "$new" "$f" && say "osu!lazer is now $new ($f)." || say "osu!lazer stays at $v."; fi
    [ "$f" != "$APP" ] || [ -f "$DESK" ] || entry
    exit 0
done

# 4. none at all
if [ -e /etc/NIXOS ] || grep -qs '^ID=nixos' /etc/os-release; then
    say "osu!lazer is not installed. On NixOS it comes from configuration.nix (it is marked unfree, so allow that one package):
    environment.systemPackages = [ pkgs.osu-lazer-bin ];
    nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ \"osu-lazer-bin\" ];
then run sudo nixos-rebuild switch."
    exit 0
fi
[ -n "$new" ] || { say "osu!lazer is not installed, and GitHub could not be reached to fetch it. Run  plectrum osu  later."; exit 0; }
have fusermount3 || have fusermount || say "AppImages need FUSE (the fuse3 package) to start. osu!lazer is installed anyway."
fetch "$new" "$APP" || { say "osu!lazer could not be installed now. Run  plectrum osu  later."; exit 0; }
entry
say "Installed osu!lazer $new. It is in the launcher as osu!, and it updates itself from then on."
