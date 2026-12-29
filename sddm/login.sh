#!/usr/bin/env bash
# The login screen, as root: `login.sh on USER` from install.sh --login-screen, `login.sh off` from uninstall.sh.
# `on` copies the theme, tries it as SDDM's own user, and only then chooses it where KDE's settings keep that choice.
# USER may write the folder with the colours and pictures of the skin. Everything that runs belongs to root.
set -euo pipefail
umask 022
here=$(dirname "$(readlink -f "$0")")
themes=/usr/share/sddm/themes theme=$themes/plectrum data=/var/lib/plectrum conf=/etc/sddm.conf.d/kde_settings.conf
say() { printf '\033[1;33m•\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }
current() { awk -F= '/^[[:space:]]*\[/ {t = /^[[:space:]]*\[Theme\]/} t && /^[[:space:]]*Current[[:space:]]*=/ {sub(/^[^=]*=[[:space:]]*/, ""); v = $0} END {print v}' "$1" 2>/dev/null || true; }
chosen() {      # "theme<tab>file": SDDM reads these in this order, and the last one wins
    local f v out=
    for f in /usr/lib/sddm/sddm.conf.d/*.conf /etc/sddm.conf.d/*.conf /etc/sddm.conf; do
        [ -f "$f" ] || continue
        v=$(current "$f"); [ -z "$v" ] || out="$v"$'\t'"$f"
    done
    printf '%s\n' "$out"
}
choose() {      # writes or clears Current= in KDE's file
    mkdir -p /etc/sddm.conf.d; touch "$conf"
    awk -v v="$1" '
        function put() { if (inside && !done && v != "") print "Current=" v; if (inside) done = 1 }
        /^[[:space:]]*\[/ { put(); inside = /^[[:space:]]*\[Theme\]/ }
        inside && /^[[:space:]]*Current[[:space:]]*=/ { put(); next }
        { print }
        END { put(); if (!done && v != "") print "[Theme]\nCurrent=" v }' "$conf" >"$conf.plectrum"
    chmod 644 "$conf.plectrum"; mv "$conf.plectrum" "$conf"
    grep -q = "$conf" || rm -f "$conf"
}

case ${1:-} in
on)
    id "${2:?whose skin?}" >/dev/null
    [ -d "$themes" ] && [ -w "$themes" ] || die "$themes cannot be written on this system, so the login screen stays as it is."
    rm -rf "$theme.new"; mkdir "$theme.new"
    cp -r "$here"/plectrum/* "$theme.new/"
    ln -s "$data/login/theme.conf" "$theme.new/theme.conf.user"
    chown -R root:root "$theme.new"; chmod -R u=rwX,go=rX "$theme.new"
    install -d -m 755 "$data"; install -d -m 755 -o "$2" "$data/login"
    # SDDM says what is wrong only on a terminal and only if it is not called sddm, otherwise in the journal
    who=$(id -un sddm 2>/dev/null || echo nobody) rc=0
    out=$(cd / && python3 -Ic 'import os, pty, sys; sys.exit(os.waitstatus_to_exitcode(pty.spawn(sys.argv[1:])))' \
        runuser -u "$who" -- env -u DISPLAY -u WAYLAND_DISPLAY USER=plectrum QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
        timeout 5 sddm-greeter-qt6 --test-mode --theme "$theme.new" 2>&1 </dev/null) || rc=$?
    if [ $rc != 124 ] || ! grep -q "Loading file.*/Main.qml" <<<"$out" || grep -qi "fallback to embedded" <<<"$out"; then
        rm -rf "$theme.new"; [ -d "$theme" ] || rm -rf "$data"
        grep -i "error\|\.qml\|fail\|not found" <<<"$out" | grep -v "Socket error\|Loading file\|propertyCache" | tail -5 >&2 || true
        die "Your SDDM could not show Plectrum's login screen, so it stays as it was."
    fi
    rm -rf "$theme"; mv "$theme.new" "$theme"
    old=$(current "$conf")
    [ -f "$data/before" ] && [ "$old" = plectrum ] || printf '%s\n' "$old" >"$data/before"
    choose plectrum
    IFS=$'\t' read -r now file <<<"$(chosen)"
    if [ "$now" = plectrum ]; then say "The login screen is ready for the next time you log in"
    else say "The login screen is installed, but $file chooses the theme \"$now\". Change that line to Current=plectrum to see it."; fi ;;
off)
    if [ "$(current "$conf")" = plectrum ]; then
        old=$(cat "$data/before" 2>/dev/null || true)
        [ -z "$old" ] || [ -d "$themes/$old" ] || old=
        choose "$old"
    fi
    IFS=$'\t' read -r now file <<<"$(chosen)" || true
    [ "$now" != plectrum ] || say "$file still names the theme \"plectrum\": take that line out, or SDDM shows its plainest screen."
    rm -rf "$theme" "$theme.new" "$data" ;;
*) die "login.sh on USER | off" ;;
esac
