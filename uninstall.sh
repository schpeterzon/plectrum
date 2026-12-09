#!/usr/bin/env bash
# Puts back every setting Plectrum changed, then removes its files. Your later changes to other settings stay.
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
[ "$(id -u)" -ne 0 ] || die "Run this as yourself, not as root."
live=; in_plasma && live=1
systemctl --user disable --now plectrum-band.service >/dev/null 2>&1
if [ -f /etc/systemd/system/plectrum-taps.service ]; then
    say "Removing the typing service (needs sudo)"
    sudo systemctl disable --now plectrum-taps.service >/dev/null 2>&1
    sudo rm -rf /etc/systemd/system/plectrum-taps.service /usr/local/lib/plectrum; sudo systemctl daemon-reload
fi
say "Putting your settings back"
# only if somebody picked Plectrum in System Settings, under Global Theme
[ -n "$live" ] && [ "$(rawget kdeglobals "[KDE]" LookAndFeelPackage)" = org.plectrum.desktop ] && plasma-apply-lookandfeel -a "$(cat "$HOME_P/old-global" 2>/dev/null || echo org.kde.breeze.desktop)" >/dev/null 2>&1
[ -n "$live" ] && [ -f "$HOME_P/old-scheme" ] && plasma-apply-colorscheme "$(cat "$HOME_P/old-scheme")" >/dev/null 2>&1
# ask KDE for the old pointer first, so GTK apps hear about it too
cursor=$(sed -n 's/^kcminputrc\t\[Mouse\]\tcursorTheme\t=//p' "$UNDO" 2>/dev/null)
[ -n "$cursor" ] || cursor=$(CONF="$CONF/kdedefaults" rawget kcminputrc "[Mouse]" cursorTheme || echo breeze_cursors)
[ -n "$live" ] && plasma-apply-cursortheme "$cursor" >/dev/null 2>&1
if [ -f "$UNDO" ]; then
    while IFS=$'\t' read -r file group key was; do
        if [ "$was" = - ]; then unset_key "$file" "$group" "$key"; else write "$file" "$group" "$key" "${was#=}"; fi
    done <"$UNDO"
fi
if [ -n "$live" ]; then
    refresh
    for e in plectrum_strike wobblywindows; do [ "$(kreadconfig6 --file kwinrc --group Plugins --key ${e}Enabled --default false)" = true ] || kwin_call /Effects org.kde.kwin.Effects unloadEffect s $e; done
    for e in scale glide fade; do kwin_call /Effects org.kde.kwin.Effects reconfigureEffect s $e; done
    [ "$(kreadconfig6 --file kwinrc --group Plugins --key scaleEnabled --default true)" = true ] && kwin_call /Effects org.kde.kwin.Effects loadEffect s scale
    kwin_call /Scripting org.kde.kwin.Scripting unloadScript s plectrum_events
    shell_stop
fi
[ -f "$HOME_P/layout.before" ] && cp "$HOME_P/layout.before" "$CONF/$LAYOUT"
if [ -f "$HOME_P/views.before" ]; then     # panel size, auto-hide and so on
    views='/^\[/{v = /^\[PlasmaViews\]/} v == want'
    { awk -v want=0 "$views" "$CONF/plasmashellrc"; awk -v want=1 "$views" "$HOME_P/views.before"; } >"$HOME_P/views.new" 2>/dev/null && cat "$HOME_P/views.new" >"$CONF/plasmashellrc"
fi
rm -rf "$DATA"/plasma/plasmoids/org.plectrum.* "$DATA/plasma/look-and-feel/org.plectrum.desktop" "$DATA/plasma/desktoptheme/plectrum" "$DATA"/aurorae/themes/plectrum-* \
    "$DATA"/color-schemes/Plectrum*.colors "$DATA"/konsole/Plectrum* "$HOME/.icons/Plectrum" "$DATA/icons/hicolor/scalable/apps/plectrum.svg" "$DATA/sounds/plectrum" "$DATA/fonts/plectrum" \
    "$DATA/kwin/effects/plectrum_strike" "$DATA/kwin/scripts/plectrum_events" "$CONF/systemd/user/plectrum-band.service" "$CONF/autostart/plectrum-setup.desktop" \
    "$CONF/plectrum" "${XDG_CACHE_HOME:-$HOME/.cache}/plectrum" "$HOME/.local/bin/plectrum" "$HOME_P"
fc-cache "$DATA/fonts" >/dev/null 2>&1
systemctl --user daemon-reload
[ -n "$live" ] && shell_start
say "Plectrum is gone. Log out and back in to finish. The packages it installed (mpv and a few libraries) are still there."
