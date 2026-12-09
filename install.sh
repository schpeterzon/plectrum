#!/usr/bin/env bash
# Plectrum for KDE Plasma 6.3 or newer (CachyOS/Arch, Fedora, Debian 13).
#   ./install.sh [--finish sunburst|surf|midnight|bubblegum] [--taps] [--keep-panel] [--reset-layout] [--no-deps]
#     --taps          a soft click as you type and a streak counter (a small sandboxed system service)
#     --keep-panel    leave your panels alone
#     --reset-layout  set up the panel and desktop again (an update normally leaves them as they are)
#     --no-deps       do not install packages
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
. ./lib.sh
finish=$(cat "$HOME_P/finish" 2>/dev/null || echo sunburst) taps= layout= deps=1
while [ $# -gt 0 ]; do
    case $1 in
        --finish) finish=${2:-}; shift ;;
        --taps) taps=1 ;; --keep-panel|--reset-layout) layout="$layout $1" ;; --no-deps) deps= ;;
        -h|--help) sed -n '2,7s/^# \{0,1\}//p' "$0"; exit ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac; shift
done
case $finish in sunburst|surf|midnight|bubblegum) ;; *) die "Finishes are sunburst, surf, midnight and bubblegum." ;; esac
[ "$(id -u)" -ne 0 ] || die "Run this as yourself, not as root. It asks for sudo when it needs it."

if have pacman; then
    plasma="sudo pacman -S --needed plasma-meta konsole dolphin" inst="sudo pacman -S --needed --noconfirm"
    v=$(pacman -Q plasma-workspace 2>/dev/null | cut -d' ' -f2 || true)
    pk="python python-numpy python-gobject python-mutagen mpv libpulse aurorae"
elif have dnf; then
    plasma="sudo dnf install @kde-desktop-environment" inst="sudo dnf install -y"
    v=$(rpm -q --qf '%{VERSION}' plasma-workspace 2>/dev/null || true)
    pk="python3 python3-numpy python3-gobject python3-mutagen mpv pulseaudio-libs pulseaudio-utils aurorae"
elif have apt-get; then
    plasma="sudo apt install kde-plasma-desktop" inst="sudo apt-get install -y"
    v=$(dpkg-query -W -f '${Version}' plasma-workspace 2>/dev/null || true)
    pk="python3 python3-numpy python3-gi python3-mutagen mpv libpulse0 pulseaudio-utils"
else die "This needs pacman, dnf or apt."; fi

have plasmashell || die "KDE Plasma is not installed. Install it, log in to a Plasma session and run this again:
    $plasma"
v=${v#*:}; v=${v%%[-+~]*}        # drop the epoch and the packaging suffix
[ "$(printf '%s\n' 6.3 "${v:-0}" | sort -V | head -1)" = 6.3 ] || die "Plectrum needs Plasma 6.3 or newer; this is ${v:-unknown}. (Debian: version 13.)"

if [ -n "$deps" ]; then
    say "Installing packages"
    $inst $pk
fi

if [ -d "$DATA/hitcircle" ] || [ -f "$CONF/systemd/user/hitcircle-hitsounds.service" ]; then
    say "Removing the old Hitcircle theme"
    b=$(ls -d "$DATA"/hitcircle/backup-* 2>/dev/null | head -1 || true)
    u=../hitcircle-plasma/uninstall.sh live=; in_plasma && live=1
    if [ -f "$u" ]; then bash "$u" ${b:+--restore "$b"} >/dev/null 2>&1 || true
    else systemctl --user disable --now hitcircle-hitsounds.service 2>/dev/null || true; rm -f "$CONF/systemd/user/hitcircle-hitsounds.service"; fi
    # it leaves its own choices in files that did not exist before it
    case $(rawget konsolerc "[Desktop Entry]" DefaultProfile || true) in Hitcircle*) unset_key konsolerc "[Desktop Entry]" DefaultProfile ;; esac
    case $(rawget kcminputrc "[Mouse]" cursorTheme || true) in Hitcircle*) unset_key kcminputrc "[Mouse]" cursorTheme; unset_key kcminputrc "[Mouse]" cursorSize ;; esac
    [ "$(rawget kwinrc "[Plugins]" mouseclickEnabled || true)" = true ] || kwin_call /Effects org.kde.kwin.Effects unloadEffect s mouseclick || true
    [ -z "$live" ] || { sleep 1; for _ in $(seq 60); do in_plasma && break; sleep 0.25; done; sleep 2; }     # it restarts plasmashell
    id -nG | grep -qw input && say "The old theme asked you to join the 'input' group. Plectrum does not need it: sudo gpasswd -d $USER input"
fi

say "Copying files"
mkdir -p "$HOME_P" "$CONF/plectrum" "$CONF/systemd/user" "$CONF/autostart" "$HOME/.local/bin" "$DATA"/{plasma/plasmoids,plasma/look-and-feel,plasma/desktoptheme,aurorae/themes,color-schemes,konsole,sounds,icons/hicolor/scalable/apps,fonts/plectrum,kwin/effects,kwin/scripts}
put() { rm -rf "$2/$(basename "$1")"; cp -r "$1" "$2/"; }
for d in band music theme/wallpapers; do put $d "$HOME_P"; done
rm -rf "$HOME_P/band/__pycache__"
cp lib.sh apply.sh uninstall.sh "$HOME_P/"
install -m755 plectrum "$HOME/.local/bin/plectrum"

for p in plasma/plasmoids/*; do
    put "$p" "$DATA/plasma/plasmoids"
    cp -r plasma/shared "$DATA/plasma/plasmoids/$(basename "$p")/contents/ui/"
done
put plasma/look-and-feel/org.plectrum.desktop "$DATA/plasma/look-and-feel"
cp -r plasma/shared "$DATA/plasma/look-and-feel/org.plectrum.desktop/contents/splash/"
put theme/desktoptheme/plectrum "$DATA/plasma/desktoptheme"
for t in theme/aurorae/*; do put "$t" "$DATA/aurorae/themes"; done
cp theme/color-schemes/* "$DATA/color-schemes/"; cp theme/konsole/* "$DATA/konsole/"; cp theme/icons/plectrum.svg "$DATA/icons/hicolor/scalable/apps/"
mkdir -p "$HOME/.icons"; put theme/cursors/Plectrum "$HOME/.icons"     # KDE does not look for pointers in ~/.local/share/icons everywhere
put theme/sounds/plectrum "$DATA/sounds"
put kwin/effects/plectrum_strike "$DATA/kwin/effects"; put kwin/scripts/plectrum_events "$DATA/kwin/scripts"
cp fonts/*.ttf plasma/shared/fonts/*.ttf "$DATA/fonts/plectrum/"; fc-cache "$DATA/fonts" >/dev/null 2>&1 || true
cp band/plectrum-band.service "$CONF/systemd/user/"
echo "$finish" >"$HOME_P/finish"

if [ -n "$taps" ]; then
    say "Installing the typing service"
    sudo install -Dm644 band/tapd.py /usr/local/lib/plectrum/tapd.py
    sed "s/@UID@/$(id -u)/" band/plectrum-taps.service | sudo tee /etc/systemd/system/plectrum-taps.service >/dev/null
    sudo systemctl daemon-reload
    sudo systemctl enable plectrum-taps.service >/dev/null 2>&1
    sudo systemctl restart plectrum-taps.service
fi

if in_plasma; then
    say "Tuning up"
    bash "$HOME_P/apply.sh" "$finish" $layout
    say "Done. Log out and back in once so every app picks up the font and pointer."
else
    printf '[Desktop Entry]\nType=Application\nName=Plectrum setup\nExec=bash "%s" %s %s\nOnlyShowIn=KDE;\n' "$HOME_P/apply.sh" "$finish" "$layout" >"$CONF/autostart/plectrum-setup.desktop"
    say "Done. Log in to a Plasma session and Plectrum sets itself up."
fi
say "Undo everything: ~/.local/bin/plectrum uninstall"
