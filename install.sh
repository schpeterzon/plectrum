#!/usr/bin/env bash
# Plectrum for KDE Plasma 6.3 or newer (CachyOS/Arch, Fedora, Debian 13, NixOS).
#   ./install.sh [--skin FILE.osk] [--taps] [--login-screen] [--terminal] [--keep-panel] [--reset-layout] [--no-osu] [--no-deps]
#     --skin FILE     start with this osu! skin (you can change it any time)
#     --taps          hit sounds as you type and a combo counter (a small sandboxed system service)
#     --login-screen  the login screen too, if yours is SDDM's
#     --terminal      install kitty and zsh, make kitty KDE's terminal and zsh your shell (both follow the skin)
#     --keep-panel    leave your panels alone
#     --reset-layout  set up the panel and desktop again (an update normally leaves them as they are)
#     --no-osu        do not install or update osu!lazer
#     --no-deps       do not install packages (NixOS: do not rebuild the Nix environment if there is one)
set -euo pipefail
from=$PWD
cd "$(dirname "$(readlink -f "$0")")"
. ./lib.sh
skin= taps= login= terminal= layout= deps=1 osu=1
while [ $# -gt 0 ]; do
    case $1 in
        --skin) skin=$(cd "$from" && readlink -e "${2:-}") || die "There is no file ${2:-}"; shift ;;
        --taps) taps=1 ;; --login-screen) login=1 ;; --terminal) terminal=1 ;;
        --keep-panel|--reset-layout) layout="$layout $1" ;; --no-deps) deps= ;; --no-osu) osu= ;;
        -h|--help) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac; shift
done
[ "$(id -u)" -ne 0 ] || die "Run this as yourself, not as root. It asks for sudo when it needs it."

nixos=
if [ -e /etc/NIXOS ] || grep -qs '^ID=nixos' /etc/os-release; then
    # nothing to install system-wide: Python, mpv and friends are built with Nix into ~/.local/share/plectrum/env
    nixos=1 inst=nix_deps pk= fuse=
    plasma="services.desktopManager.plasma6.enable = true;  in configuration.nix, then sudo nixos-rebuild switch"
    v=
    nix_deps() {
        local err; err=$(mktemp)
        say "Building what Plectrum needs with Nix: Python, mpv and a few tools (the first time downloads them)"
        mkdir -p "$HOME_P"
        if ! nix-build nix/deps.nix --out-link "$HOME_P/env" >/dev/null 2>"$err"; then
            # no <nixpkgs> on this system (flakes only): take nixpkgs from the flake registry
            nix --extra-experimental-features "nix-command flakes" build --impure --out-link "$HOME_P/env" \
                --file nix/deps.nix --arg pkgs 'import (builtins.getFlake "nixpkgs") { }' 2>>"$err" \
                || { tail -5 "$err" >&2; rm -f "$err"; die "Nix could not build Plectrum's environment (the errors are above)."; }
        fi
        rm -f "$err"
        use_env
    }
elif have pacman; then
    plasma="sudo pacman -S --needed plasma-meta konsole dolphin" inst="sudo pacman -S --needed --noconfirm"
    v=$(pacman -Q plasma-workspace 2>/dev/null | cut -d' ' -f2 || true)
    pk="python python-numpy python-gobject python-mutagen python-pillow mpv libpulse aurorae" fuse=fuse3
elif [ -e /run/ostree-booted ] && have rpm-ostree; then     # Bazzite, Kinoite, Aurora: dnf is blocked there
    plasma="rpm-ostree rebase to a KDE image (Kinoite, Aurora or Bazzite)" inst=layer
    v=$(rpm -q --qf '%{VERSION}' plasma-workspace 2>/dev/null || true)
    pk="python3 python3-numpy python3-gobject python3-mutagen python3-pillow mpv pulseaudio-libs pulseaudio-utils aurorae" fuse=fuse3
    layer() {       # adds only what the image lacks
        local miss=() p
        for p; do rpm -q "$p" >/dev/null 2>&1 || miss+=("$p"); done
        [ ${#miss[@]} -gt 0 ] || return 0
        say "Adding ${miss[*]} to the system (rpm-ostree, this takes a few minutes)"
        sudo rpm-ostree install --idempotent --allow-inactive --apply-live "${miss[@]}" && return 0
        if rpm-ostree status --pending-exit-77 >/dev/null 2>&1; then     # 77: it already staged them, only the live apply failed
            sudo rpm-ostree install --idempotent --allow-inactive "${miss[@]}" || die "rpm-ostree could not add: ${miss[*]}"
        fi
        die "The packages arrive with the next boot. Restart the computer and run ./install.sh again."
    }
elif have dnf; then
    plasma="sudo dnf install @kde-desktop-environment" inst="sudo dnf install -y"
    v=$(rpm -q --qf '%{VERSION}' plasma-workspace 2>/dev/null || true)
    pk="python3 python3-numpy python3-gobject python3-mutagen python3-pillow mpv pulseaudio-libs pulseaudio-utils aurorae" fuse=fuse3
elif have apt-get; then
    plasma="sudo apt install kde-plasma-desktop" inst="sudo apt-get install -y"
    v=$(dpkg-query -W -f '${Version}' plasma-workspace 2>/dev/null || true)
    pk="python3 python3-numpy python3-gi python3-mutagen python3-pil mpv libpulse0 pulseaudio-utils qml6-module-qtquick-shapes" fuse=fuse3
else die "This needs pacman, dnf, apt or NixOS."; fi

have plasmashell || die "KDE Plasma is not installed. Install it, log in to a Plasma session and run this again:
    $plasma"
[ -n "$v" ] || v=$(plasmashell --version 2>/dev/null | awk '{print $NF}' || true)
[ -n "$v" ] || v=$(kwin_wayland --version 2>/dev/null | awk '{print $NF}' || true)      # over ssh plasmashell finds no screen and says nothing; KWin has the same number
v=${v#*:}; v=${v%%[-+~]*}        # drop the epoch and the packaging suffix
[ "$(printf '%s\n' 6.3 "${v:-0}" | sort -V | head -1)" = 6.3 ] || die "Plectrum needs Plasma 6.3 or newer; this is ${v:-unknown}. (Debian: version 13.)"

if [ -n "$nixos" ]; then
    # NixOS keeps programs and login shells in configuration.nix, so --terminal can only use what is there
    [ -z "$terminal" ] || { have kitty && have zsh; } || die "On NixOS, --terminal needs kitty and zsh from your configuration.nix. Add
    environment.systemPackages = with pkgs; [ kitty zsh-syntax-highlighting zsh-autosuggestions ];
    programs.zsh.enable = true;
    users.users.$(id -un).shell = pkgs.zsh;
then run sudo nixos-rebuild switch, log out and in, and run this again."
    [ -z "$deps" ] && [ -x "$HOME_P/env/bin/python3" ] || deps=1      # the environment is not optional here
elif [ -n "$terminal" ]; then pk="$pk kitty zsh zsh-syntax-highlighting zsh-autosuggestions"; fi
[ -z "$osu" ] || pk="$pk $fuse"      # ppy's osu!lazer is an AppImage, and AppImages start through FUSE
if [ -n "$deps" ]; then
    [ -n "$nixos" ] || say "Installing packages"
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

# From here on the new files are in place, but the desktop is not set up yet. Should something stop this halfway (a closed
# window, logging out), the next login does the rest. apply.sh takes this away when it is done
later="$CONF/autostart/plectrum-setup.desktop"
mkdir -p "$CONF/autostart"
printf '[Desktop Entry]\nType=Application\nName=Plectrum setup\nExec=bash "%s" --at-login %s\nOnlyShowIn=KDE;\n' "$HOME_P/apply.sh" "$layout" >"$later"

say "Copying files"
mkdir -p "$HOME_P" "$CONF/plectrum" "$CONF/systemd/user" "$CONF/autostart" "$HOME/.local/bin" "$DATA"/{plasma/plasmoids,plasma/shells,plasma/look-and-feel,plasma/desktoptheme,aurorae/themes,color-schemes,konsole,sounds,icons/hicolor/scalable/apps,fonts/plectrum,kwin/effects,kwin/scripts}
put() { rm -rf "$2/$(basename "$1")"; cp -r "$1" "$2/"; }
for d in band music shell; do put $d "$HOME_P"; done
rm -rf "$HOME_P/band/__pycache__"
cp lib.sh apply.sh uninstall.sh osu.sh update.sh "$HOME_P/"; cp site/install.sh "$HOME_P/get.sh"
install -m755 plectrum "$HOME/.local/bin/plectrum"

for p in plasma/plasmoids/*; do
    put "$p" "$DATA/plasma/plasmoids"
    cp -r plasma/shared "$DATA/plasma/plasmoids/$(basename "$p")/contents/ui/"
done
put plasma/look-and-feel/org.plectrum.desktop "$DATA/plasma/look-and-feel"
cp -r plasma/shared "$DATA/plasma/look-and-feel/org.plectrum.desktop/contents/splash/"
put plasma/shells/org.plectrum.lock "$DATA/plasma/shells"
cp -r plasma/shared "$DATA/plasma/shells/org.plectrum.lock/contents/lockscreen/"
put theme/desktoptheme/plectrum "$DATA/plasma/desktoptheme"
cp theme/icons/plectrum.svg "$DATA/icons/hicolor/scalable/apps/"
mkdir -p "$DATA/icons/plectrum-panel"; rm -rf "$DATA/icons/plectrum-panel/status"; cp -r theme/icontheme/status "$DATA/icons/plectrum-panel/"     # apply.sh writes its index.theme
mkdir -p "$HOME/.icons"; put theme/cursors/Plectrum "$HOME/.icons"     # KDE does not look for pointers in ~/.local/share/icons everywhere
put theme/sounds/plectrum "$DATA/sounds"
for e in kwin/effects/*; do put "$e" "$DATA/kwin/effects"; done
put kwin/scripts/plectrum_events "$DATA/kwin/scripts"
mkdir -p "$HOME_P/kwin"; put kwin/outline "$HOME_P/kwin"
put union "$HOME_P"
put sddm "$HOME_P"; cp -r plasma/shared "$HOME_P/sddm/plectrum/"; cp fonts/Quicksand-Variable.ttf "$HOME_P/sddm/plectrum/shared/fonts/"
mkdir -p "$DATA/kwin/tabbox"; put kwin/tabbox/org.plectrum.windows "$DATA/kwin/tabbox"
cp -r plasma/shared "$DATA/kwin/tabbox/org.plectrum.windows/contents/ui/"
cp -r plasma/shared "$DATA/kwin/effects/plectrum_overview/contents/ui/"
rm -f "$DATA"/fonts/plectrum/*; cp fonts/*.ttf plasma/shared/fonts/*.ttf "$DATA/fonts/plectrum/"; fc-cache "$DATA/fonts" >/dev/null 2>&1 || true
if [ -x "$HOME_P/env/bin/python3" ]; then      # NixOS: there is no python3 of the system's to run it with
    sed "s#^ExecStart=/usr/bin/env python3 #ExecStart=$HOME_P/env/bin/python3 #" band/plectrum-band.service >"$CONF/systemd/user/plectrum-band.service"
else cp band/plectrum-band.service "$CONF/systemd/user/"; fi
# double-click an .osk file to wear it
mkdir -p "$DATA/mime/packages" "$DATA/applications"
cp theme/plectrum-osk.xml "$DATA/mime/packages/"; sed "s#@HOME@#$HOME#" theme/plectrum-skin.desktop >"$DATA/applications/plectrum-skin.desktop"
sed "s#@HOME_P@#$HOME_P#" theme/plectrum-update.desktop >"$DATA/applications/plectrum-update.desktop"      # the settings' Update button
update-mime-database "$DATA/mime" >/dev/null 2>&1 || true; update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
# every file is in place, so this is the new Plectrum: the settings compare it with GitHub. A download has its commit in the file `commit`, a clone asks git
commit=$(cat commit); case $commit in *[!0-9a-f]*) commit=$(git rev-parse HEAD 2>/dev/null || true) ;; esac
printf 'repo=%s\nref=%s\ncommit=%s\n' "${PLECTRUM_REPO:-schpeterzon/plectrum}" "${PLECTRUM_REF:-main}" "$commit" >"$HOME_P/version"
[ -z "$skin" ] || (cd / && python3 "$HOME_P/band/skin.py" use "$skin" >/dev/null) || say "That skin did not work, so you get the standard one."

# osu!lazer itself: installed if missing, updated if old (osu.sh never stops the install)
[ -z "$osu" ] || bash "$HOME_P/osu.sh" || say "osu!lazer was not set up. Run  plectrum osu  later."

if [ -n "$terminal" ]; then
    have kitty && have zsh || die "--terminal needs kitty and zsh. Install them, or run this without --no-deps."
    : >"$HOME_P/terminal.wanted"
    shell=$(getent passwd "$(id -un)" | cut -d: -f7)
    if [ "$(basename "$shell")" != zsh ] && [ -n "$nixos" ]; then
        say "To make zsh your shell, add  users.users.$(id -un).shell = pkgs.zsh;  to configuration.nix and run sudo nixos-rebuild switch."
    elif [ "$(basename "$shell")" != zsh ]; then
        say "Making zsh your shell (needs sudo)"
        [ -f "$HOME_P/old-shell" ] || echo "$shell" >"$HOME_P/old-shell"
        sudo usermod -s "$(command -v zsh)" "$(id -un)" || say "Your shell stays as it is."
    fi
fi

if [ -n "$taps" ] && [ -n "$nixos" ]; then
    if [ -S /run/plectrum-taps/sock ]; then say "The typing service from your configuration.nix is running."
    else say "On NixOS the typing service comes from configuration.nix. Add this, then run sudo nixos-rebuild switch:
    imports = [ \"\${builtins.fetchTarball \"https://github.com/schpeterzon/plectrum/archive/main.tar.gz\"}/nix/taps.nix\" ];
    services.plectrum-taps = { enable = true; user = \"$(id -un)\"; };"
    fi
elif [ -n "$taps" ]; then
    say "Installing the typing service"
    # a wrong password must not cost you the rest of the update
    { sudo install -Dm644 band/tapd.py /usr/local/lib/plectrum/tapd.py &&
        sed "s/@UID@/$(id -u)/" band/plectrum-taps.service | sudo tee /etc/systemd/system/plectrum-taps.service >/dev/null &&
        sudo systemctl daemon-reload && sudo systemctl enable plectrum-taps.service >/dev/null 2>&1 && sudo systemctl restart plectrum-taps.service
    } || say "The typing service was left as it was. The rest of Plectrum works without it."
fi

manager=$(basename "$(readlink -e /etc/systemd/system/display-manager.service)" .service)
if [ -n "$login" ] && [ -n "$nixos" ]; then
    if [ -d /run/current-system/sw/share/sddm/themes/plectrum ]; then say "The login screen from your configuration.nix is in place."
    else say "On NixOS the login screen comes from configuration.nix. Add this, then run sudo nixos-rebuild switch:
    imports = [ \"\${builtins.fetchTarball \"https://github.com/schpeterzon/plectrum/archive/main.tar.gz\"}/nix/login.nix\" ];
    services.plectrum-login = { enable = true; user = \"$(id -un)\"; };"
    fi
elif [ -n "$login" ] && { [ "$manager" != sddm ] || ! have sddm-greeter-qt6; }; then
    say "Your login screen is not SDDM's${manager:+ (it is $manager)}, so it stays as it is. Only SDDM takes themes."
elif [ -n "$login" ] && diff -rq -x theme.conf.user "$HOME_P/sddm/plectrum" /usr/share/sddm/themes/plectrum >/dev/null 2>&1 &&
    [ -w /var/lib/plectrum/login ] && grep -qs '^Current=plectrum$' /etc/sddm.conf.d/kde_settings.conf; then :      # nothing new: no password needed
elif [ -n "$login" ]; then
    say "Setting up the login screen (needs sudo)"
    sudo bash "$HOME_P/sddm/login.sh" on "$(id -un)" || say "The rest of Plectrum works without it."
fi

if in_plasma; then
    say "Setting up the desktop"
    bash "$HOME_P/apply.sh" $layout
    say "Done. Log out and back in once so every app picks up the font and pointer."
else
    say "Done. Log in to a Plasma session and Plectrum sets itself up."
fi
say "Undo everything: ~/.local/bin/plectrum uninstall"
