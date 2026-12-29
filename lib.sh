# shared by install.sh, apply.sh, uninstall.sh and the `plectrum` command
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
HOME_P="$DATA/plectrum"
UNDO="$HOME_P/undo.tsv"
LAYOUT="plasma-org.kde.plasma.desktop-appletsrc"
LOCK_LAYOUT="plasma-org.plectrum.lock-appletsrc"       # only a link to it: see lock_screen in apply.sh
# NixOS: Python, mpv and friends live in an environment install.sh built with Nix (nix/deps.nix)
use_env() { case ":$PATH:" in *":$HOME_P/env/bin:"*) ;; *) [ -x "$HOME_P/env/bin/python3" ] && PATH="$HOME_P/env/bin:$PATH" ;; esac; return 0; }
use_env
# Plasma keeps the global theme's defaults here; without it KDE's tools misread the current settings
case ":${XDG_CONFIG_DIRS:-}:" in *kdedefaults*) ;; *) export XDG_CONFIG_DIRS="$CONF/kdedefaults:${XDG_CONFIG_DIRS:-/etc/xdg}" ;; esac
have() { command -v "$1" >/dev/null 2>&1; }
say() { printf '\033[1;33m•\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

in_plasma() { busctl --user status org.kde.plasmashell >/dev/null 2>&1; }

# the value in the user's own file (not inherited defaults); fails if it is not set there
rawget() { awk -v g="$2" -v k="$3" '$0==g{s=1;next} /^\[/{s=0} s&&index($0,k"=")==1{print substr($0,length(k)+2);f=1;exit} END{exit !f}' "$CONF/$1" 2>/dev/null; }

write() {   # file "[Group][Sub]" key value | --delete
    local a=() g rest="$2"
    while [ -n "$rest" ]; do g="${rest#\[}"; a+=(--group "${g%%\]*}"); rest="${g#*\]}"; done
    kwriteconfig6 --file "$1" "${a[@]}" --key "$3" -- "$4"
}
# kwriteconfig6 --delete would leave a marker that hides the distribution's own default, so drop the line (and an emptied group)
unset_key() {
    local f="$CONF/$1"; [ -f "$f" ] || return 0
    awk -v g="$2" -v k="$3" 'function flush() { if (head != "" && (body != "" || head != g)) printf "%s\n%s", head, body; else if (head == "") printf "%s", body; head = body = "" }
        /^\[/ { flush(); head = $0; next } head == g && (index($0, k "=") == 1 || index($0, k "[") == 1) { next } { if (!(head == g && body == "" && $0 == "")) body = body $0 "\n" } END { flush() }' "$f" >"$f.plectrum" \
        && cat "$f.plectrum" >"$f"; rm -f "$f.plectrum"; [ -s "$f" ] || rm -f "$f"
}

noted() { grep -qsF "$(printf '%s\t%s\t%s\t' "$1" "$2" "$3")" "$UNDO"; }
note() {    # remember the old value, the first time only
    local old
    if ! noted "$@"; then
        if old=$(rawget "$1" "$2" "$3"); then printf '%s\t%s\t%s\t=%s\n' "$1" "$2" "$3" "$old" >>"$UNDO"
        else printf '%s\t%s\t%s\t-\n' "$1" "$2" "$3" >>"$UNDO"; fi
    fi
}
setk() { note "$@"; write "$@"; }

shell_js() { busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$1" >/dev/null 2>&1; }
shell_out() { busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$1" 2>/dev/null | sed 's/^s "//; s/"$//'; }     # what the script print()s
# Plasma writes its panels to a file on the way out, so the file can only be edited once it is really gone. It runs as a
# service, or on its own when somebody started it by hand
shell_stop() {
    local pid n
    pid=$(busctl --user call org.freedesktop.DBus / org.freedesktop.DBus GetConnectionUnixProcessID s org.kde.plasmashell 2>/dev/null); pid=${pid#u }
    systemctl --user stop plasma-plasmashell.service 2>/dev/null
    [ -n "$pid" ] || return 0
    for n in $(seq 60); do
        case $(cut -d' ' -f3 "/proc/$pid/stat" 2>/dev/null) in ''|Z) return 0 ;; esac
        [ "$n" != 1 ] || busctl --user call org.kde.plasmashell /MainApplication org.qtproject.Qt.QCoreApplication quit >/dev/null 2>&1
        [ "$n" != 40 ] || kill "$pid" 2>/dev/null       # it does not listen
        sleep 0.25
    done
    return 1
}
shell_start() {
    rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}"/plasmashell/qmlcache
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null
    systemctl --user start plasma-plasmashell.service 2>/dev/null || (setsid kstart plasmashell >/dev/null 2>&1 &)
    for _ in $(seq 60); do in_plasma && return 0; sleep 0.25; done
}
kwin_call() { busctl --user call org.kde.KWin "$@" >/dev/null 2>&1; }
# load one of KDE's window effects again, if it is on (these two are off unless somebody turned them on)
kde_effect() {
    local on=true; case $1 in magiclamp|fadedesktop) on=false ;; esac
    [ "$(kreadconfig6 --file kwinrc --group Plugins --key "${1}Enabled" --default $on)" = true ] && kwin_call /Effects org.kde.kwin.Effects loadEffect s "$1"
}
# tell running apps the icon theme changed (what System Settings does)
icons_changed() {
    local c; for c in /usr/lib/plasma-changeicons /usr/libexec/plasma-changeicons /usr/lib/*/libexec/plasma-changeicons "$(command -v plasma-changeicons)"; do [ -x "$c" ] && { "$c" "$1" >/dev/null 2>&1; return; }; done
    busctl --user emit /KIconLoader org.kde.KIconLoader iconChanged i 0 2>/dev/null
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 4 0 2>/dev/null
}
refresh() {
    kwin_call /KWin org.kde.KWin reconfigure
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 1 0 2>/dev/null     # fonts
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 2 0 2>/dev/null     # widget colours
}
# put back what note() remembered, and forget it (a setting Plectrum no longer changes)
restore() {
    local line
    line=$(awk -F'\t' -v f="$1" -v g="$2" -v k="$3" '$1==f && $2==g && $3==k {print; exit}' "$UNDO" 2>/dev/null)
    [ -n "$line" ] || return 0
    case ${line##*$'\t'} in -) unset_key "$1" "$2" "$3" ;; *) write "$1" "$2" "$3" "${line#*$'\t'*$'\t'*$'\t'=}" ;; esac
    awk -F'\t' -v f="$1" -v g="$2" -v k="$3" '!($1==f && $2==g && $3==k)' "$UNDO" >"$UNDO.new" && mv "$UNDO.new" "$UNDO"
}
# a value from band.conf (the desktop's settings panel writes it)
conf() { local v; v=$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\([^#]*\).*/\1/p" "$CONF/plectrum/band.conf" 2>/dev/null | tail -1); v=${v%"${v##*[![:space:]]}"}; printf '%s' "${v:-${2:-}}"; }
# a switch in band.conf that is on unless it says no (or the other way round: yes KEY no)
yes() { case $(conf "$1" "${2:-yes}" | tr "[:upper:]" "[:lower:]") in no|off|false|0) return 1 ;; esac; }
# KDE's apps in the skin's shapes (union/plectrum/contents/css/osu.css). Union, the style engine of Plasma 6.7 and later, draws
# them. Its Breeze comes first and ours lies on top, so this looks for the folder with KDE's style: css/style.css in it since 6.8, style.css before
union_breeze() {
    local d IFS=:
    for d in /run/current-system/sw/share ${XDG_DATA_DIRS:-/usr/local/share:/usr/share} /usr/share; do
        [ -f "$d/union/styles/breeze/contents/css/style.css" ] && { echo "$d/union/styles/breeze/contents"; return 0; }
        [ -f "$d/union/css/styles/breeze/style.css" ] && { echo "$d/union/css/styles/breeze"; return 0; }
    done
    return 1
}
# 6.8 can be told which style to use. 6.7 always takes the one called breeze, and looks in your folder first. That one is ours only with the marker in it
UNION_NEW="$DATA/union/styles/plectrum" UNION_OLD="$DATA/union/css/styles/breeze"
union_forget() {
    [ -n "$DATA" ] || return 0
    [ -f "$UNION_NEW/plectrum" ] && rm -rf "$UNION_NEW"
    [ -f "$UNION_OLD/plectrum" ] && rm -rf "$UNION_OLD"
    rmdir "$DATA"/union/css/styles "$DATA"/union/css "$DATA"/union/styles "$DATA"/union 2>/dev/null
    rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/union/css/breeze.cache"      # 6.7 would go on reading the style it read last
}
