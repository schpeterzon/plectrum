#!/usr/bin/env bash
# Puts back every setting Plectrum changed, then removes its files. Your later changes to other settings stay.
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
[ "$(id -u)" -ne 0 ] || die "Run this as yourself, not as root."
live=; in_plasma && live=1
systemctl --user disable --now plectrum-band.service >/dev/null 2>&1
if [ -e /etc/NIXOS ] && [ -e /etc/systemd/system/plectrum-taps.service ]; then
    say "The typing service comes from your configuration.nix: take services.plectrum-taps out of it and run sudo nixos-rebuild switch."
elif [ -f /etc/systemd/system/plectrum-taps.service ]; then
    say "Removing the typing service (needs sudo)"
    sudo systemctl disable --now plectrum-taps.service >/dev/null 2>&1
    sudo rm -rf /etc/systemd/system/plectrum-taps.service /usr/local/lib/plectrum; sudo systemctl daemon-reload
fi
if [ -e /etc/NIXOS ] && [ -d /run/current-system/sw/share/sddm/themes/plectrum ]; then
    say "The login screen comes from your configuration.nix: take services.plectrum-login out of it and run sudo nixos-rebuild switch."
elif [ -d /usr/share/sddm/themes/plectrum ] && [ -O /var/lib/plectrum/login ]; then
    say "Putting your login screen back (needs sudo)"
    sudo bash "$HOME_P/sddm/login.sh" off
fi
say "Putting your settings back"
# kitty and zsh: take out our lines; a file we made and you never added to goes too
k="$CONF/kitty/kitty.conf"
if [ -f "$k" ]; then
    # drop the two lines and the blank line apply.sh put before them
    awk -v inc="include $HOME_P/terminal/kitty.conf" -v mark="# plectrum: the colours of your osu! skin (plectrum uninstall removes these lines)" '
        $0 == mark || $0 == inc {if (n && lines[n] == "") n--; next} {lines[++n] = $0} END {for (i = 1; i <= n; i++) print lines[i]}' "$k" >"$k.plectrum" && cat "$k.plectrum" >"$k"
    rm -f "$k.plectrum"
    [ -f "$HOME_P/kitty.made" ] && ! grep -q '[^[:space:]]' "$k" && rm -f "$k" && rmdir "$CONF/kitty" 2>/dev/null
    pkill -USR1 -x kitty 2>/dev/null
fi
z="${ZDOTDIR:-$HOME}/.zshrc"
if [ -f "$z" ]; then
    grep -vF -e "$HOME_P/shell/" -e "# Made by Plectrum because there was no .zshrc" "$z" >"$z.plectrum"; cat "$z.plectrum" >"$z"; rm -f "$z.plectrum"
    [ -f "$HOME_P/zshrc.made" ] && ! grep -q '[^[:space:]]' "$z" && rm -f "$z"
fi
if [ -f "$HOME_P/old-shell" ] && [ "$(basename "$(getent passwd "$(id -un)" | cut -d: -f7)")" = zsh ]; then
    say "Giving you back $(cat "$HOME_P/old-shell") as your shell (needs sudo)"
    sudo usermod -s "$(cat "$HOME_P/old-shell")" "$(id -un)"
fi
# only if somebody picked Plectrum in System Settings, under Global Theme (apply.sh sets only its name, and the
# settings put back below give the old name back)
[ -n "$live" ] && ! grep -qsF "$(printf "kdeglobals\t[KDE]\tLookAndFeelPackage\t")" "$UNDO" && [ "$(rawget kdeglobals "[KDE]" LookAndFeelPackage)" = org.plectrum.desktop ] && plasma-apply-lookandfeel -a "$(cat "$HOME_P/old-global" 2>/dev/null || echo org.kde.breeze.desktop)" >/dev/null 2>&1
[ -n "$live" ] && [ -f "$HOME_P/old-scheme" ] && plasma-apply-colorscheme "$(cat "$HOME_P/old-scheme")" >/dev/null 2>&1
[ -f "$HOME_P/old-scheme.unset" ] && unset_key kdeglobals "[General]" ColorScheme     # it was never set: leave it unset
# ask KDE for the old pointer first, so GTK apps hear about it too
cursor=$(sed -n 's/^kcminputrc\t\[Mouse\]\tcursorTheme\t=//p' "$UNDO" 2>/dev/null)
[ -n "$cursor" ] || cursor=$(CONF="$CONF/kdedefaults" rawget kcminputrc "[Mouse]" cursorTheme || echo breeze_cursors)
[ -n "$live" ] && plasma-apply-cursortheme "$cursor" >/dev/null 2>&1
[ -f "$HOME_P/took-alt-space" ] && python3 "$HOME_P/band/keys.py" give >/dev/null 2>&1
fm=$(cat "$HOME_P/old-filemanager" 2>/dev/null)
[ -n "$fm" ] && [ "$fm" != org.kde.dolphin.desktop ] && have xdg-mime && xdg-mime default "$fm" inode/directory
if [ -f "$UNDO" ]; then
    while IFS=$'\t' read -r file group key was; do
        if [ "$was" = - ]; then unset_key "$file" "$group" "$key"; else write "$file" "$group" "$key" "${was#=}"; fi
    done <"$UNDO"
fi
unset_key kwinrc "[Effect-plectrum_strike]" Wave        # apply.sh talks to our effect through it
union_forget
for u in plasma-kwin_wayland plasma-ksmserver; do rm -f "$CONF/systemd/user/$u.service.d/plectrum.conf"; rmdir "$CONF/systemd/user/$u.service.d" 2>/dev/null; done
[ -L "$CONF/$LOCK_LAYOUT" ] && rm -f "$CONF/$LOCK_LAYOUT"
if [ -n "$live" ]; then
    refresh
    icons_changed "$(kreadconfig6 --file kdeglobals --group Icons --key Theme --default breeze)"
    for e in plectrum_strike plectrum_fly plectrum_glide plectrum_grow plectrum_overview wobblywindows; do [ "$(kreadconfig6 --file kwinrc --group Plugins --key ${e}Enabled --default false)" = true ] || kwin_call /Effects org.kde.kwin.Effects unloadEffect s $e; done
    for e in scale glide fade; do kwin_call /Effects org.kde.kwin.Effects reconfigureEffect s $e; done
    for e in scale squash magiclamp slide fadedesktop fadingpopups slidingpopups overview; do kde_effect $e; done
    kwin_call /Scripting org.kde.kwin.Scripting unloadScript s plectrum_events
    shell_stop
fi
[ -f "$HOME_P/layout.before" ] && cp "$HOME_P/layout.before" "$CONF/$LAYOUT"
if [ -f "$HOME_P/views.before" ]; then     # panel size, auto-hide and so on
    views='/^\[/{v = /^\[PlasmaViews\]/} v == want'
    { awk -v want=0 "$views" "$CONF/plasmashellrc"; awk -v want=1 "$views" "$HOME_P/views.before"; } >"$HOME_P/views.new" 2>/dev/null && cat "$HOME_P/views.new" >"$CONF/plasmashellrc"
fi
rm -rf "$DATA"/plasma/plasmoids/org.plectrum.* "$DATA/plasma/look-and-feel/org.plectrum.desktop" "$DATA/plasma/shells/org.plectrum.lock" "$DATA/plasma/desktoptheme/plectrum" "$DATA"/aurorae/themes/plectrum-* \
    "$DATA"/color-schemes/Plectrum*.colors "$DATA"/konsole/Plectrum* "$HOME"/.icons/Plectrum* "$DATA/icons/plectrum-panel" "$DATA/icons/hicolor/scalable/apps/plectrum.svg" "$DATA/sounds/plectrum" "$DATA/fonts/plectrum" \
    "$DATA/mime/packages/plectrum-osk.xml" "$DATA/applications/plectrum-skin.desktop" "$DATA/applications/plectrum-update.desktop" "$DATA"/kwin/effects/plectrum_* "$DATA/kwin/scripts/plectrum_events" "$DATA/kwin/tabbox/org.plectrum.windows" "$CONF/systemd/user/plectrum-band.service" "$CONF/autostart/plectrum-setup.desktop" \
    "$CONF/plectrum" "${XDG_CACHE_HOME:-$HOME/.cache}/plectrum" "${XDG_STATE_HOME:-$HOME/.local/state}/plectrum" "$HOME/.local/bin/plectrum" "$HOME_P"
fc-cache "$DATA/fonts" >/dev/null 2>&1
update-mime-database "$DATA/mime" >/dev/null 2>&1; update-desktop-database "$DATA/applications" >/dev/null 2>&1
systemctl --user daemon-reload
[ -n "$live" ] && shell_start
if [ -e /etc/NIXOS ]; then
    say "Plectrum is gone. Log out and back in to finish. What it built with Nix goes with the next garbage collection (nix-collect-garbage)."
else
    say "Plectrum is gone. Log out and back in to finish. The packages it installed (mpv and a few libraries) are still there."
fi
