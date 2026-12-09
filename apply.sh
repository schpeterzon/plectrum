#!/usr/bin/env bash
# Switches the running Plasma session over to Plectrum. install.sh runs this for you.
#   apply.sh [sunburst|surf|midnight|bubblegum] [--keep-panel] [--reset-layout] [--finish-only]
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
finish=$(cat "$HOME_P/finish" 2>/dev/null || echo sunburst) keep= reset= only=
for a in "$@"; do
    case $a in sunburst|surf|midnight|bubblegum) finish=$a ;; --keep-panel) keep=1 ;; --reset-layout) reset=1 ;; --finish-only) only=1 ;; *) die "Unknown option: $a" ;; esac
done
in_plasma || die "Run this inside a Plasma session."
echo "$finish" >"$HOME_P/finish"
rm -f "$CONF/autostart/plectrum-setup.desktop"
Name="Plectrum${finish^}"

# --- colours and window frames
old=$(rawget kdeglobals "[General]" ColorScheme || kreadconfig6 --file kdeglobals --group General --key ColorScheme --default BreezeLight)
[ -f "$HOME_P/old-scheme" ] || echo "$old" >"$HOME_P/old-scheme"
[ -f "$HOME_P/old-global" ] || kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage --default org.kde.breeze.desktop >"$HOME_P/old-global"
[ -n "$(rawget kdeglobals "[General]" AccentColor)" ] && { note kdeglobals "[General]" AccentColor; unset_key kdeglobals "[General]" AccentColor; }
plasma-apply-colorscheme "$Name" >/dev/null 2>&1 || say "Could not switch the colour scheme; pick $Name in System Settings."
setk kwinrc "[org.kde.kdecoration2]" library org.kde.kwin.aurorae
setk kwinrc "[org.kde.kdecoration2]" theme "__aurorae__svg__plectrum-$finish"
setk kwinrc "[org.kde.kdecoration2]" BorderSize Normal
setk kwinrc "[org.kde.kdecoration2]" BorderSizeAuto false
img="file://$HOME_P/wallpapers/plectrum-$finish.jpg"
setk kscreenlockerrc "[Greeter]" WallpaperPlugin org.kde.image
setk kscreenlockerrc "[Greeter][Wallpaper][org.kde.image][General]" Image "$img"
setk kscreenlockerrc "[Greeter][Wallpaper][org.kde.image][General]" PreviewImage "$img"
before=$(rawget konsolerc "[Desktop Entry]" DefaultProfile || true)
parent="FALLBACK/"; [ -n "$before" ] && [ "$before" != Plectrum.profile ] && [ -f "$DATA/konsole/$before" ] && parent="$DATA/konsole/$before"
[ "$before" = Plectrum.profile ] && parent=$(sed -n 's/^Parent=//p' "$DATA/konsole/Plectrum.profile" 2>/dev/null)
mkdir -p "$DATA/konsole"
printf '[Appearance]\nColorScheme=%s\n\n[General]\nName=Plectrum\nParent=%s\n' "$Name" "${parent:-FALLBACK/}" >"$DATA/konsole/Plectrum.profile"
setk konsolerc "[Desktop Entry]" DefaultProfile Plectrum.profile
if [ -n "$only" ]; then refresh; exit 0; fi

# --- style, pointer, type, splash, sound
note plasmarc "[Theme]" name
plasma-apply-desktoptheme plectrum >/dev/null 2>&1 || write plasmarc "[Theme]" name plectrum
note kcminputrc "[Mouse]" cursorTheme
plasma-apply-cursortheme Plectrum >/dev/null 2>&1 || write kcminputrc "[Mouse]" cursorTheme Plectrum
t=",-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
setk kdeglobals "[General]" font "Outfit,10.5$t"
setk kdeglobals "[General]" menuFont "Outfit,10.5$t"
setk kdeglobals "[General]" toolBarFont "Outfit,10.5$t"
setk kdeglobals "[General]" smallestReadableFont "Outfit,8.5$t"
setk kdeglobals "[WM]" activeFont "Outfit,10.5,-1,5,500,0,0,0,0,0,0,0,0,0,0,1"
setk ksplashrc "[KSplash]" Engine KSplashQML
setk ksplashrc "[KSplash]" Theme org.plectrum.desktop
setk kdeglobals "[Sounds]" Theme plectrum
setk plasma_workspace.notifyrc "[Event/startkde]" Action ""         # Plectrum plays its own hello and goodbye
setk plasma_workspace.notifyrc "[Event/exitkde]" Action ""

# --- windows
setk kwinrc "[Plugins]" plectrum_strikeEnabled true
setk kwinrc "[Plugins]" plectrum_eventsEnabled true
setk kwinrc "[Plugins]" wobblywindowsEnabled true
for e in scale glide fade; do setk kwinrc "[Plugins]" ${e}Enabled false; done
refresh
for e in scale glide fade; do kwin_call /Effects org.kde.kwin.Effects unloadEffect s $e; done
for e in plectrum_strike wobblywindows; do kwin_call /Effects org.kde.kwin.Effects loadEffect s $e; done

# --- the stage and the panel (an update leaves them as you have them)
[ -f "$HOME_P/layout.before" ] || { cp "$CONF/$LAYOUT" "$HOME_P/layout.before"; cp "$CONF/plasmashellrc" "$HOME_P/views.before"; reset=1; } 2>/dev/null
if [ -n "$reset" ] && [ -z "$keep" ]; then
    shell_js '
var pins = "";
panels().forEach(function (p) {
    p.widgets().forEach(function (w) {
        if (w.type === "org.kde.plasma.icontasks" || w.type === "org.kde.plasma.taskmanager") { w.currentConfigGroup = ["General"]; pins = pins || String(w.readConfig("launchers", "")); }
    });
    p.remove();
});
var p = new Panel;
p.location = "bottom";
p.height = 2 * Math.floor(gridUnit * 2.8 / 2);
p.floating = true;
["org.plectrum.setlist", "org.kde.plasma.icontasks", "org.kde.plasma.panelspacer", "org.plectrum.strings", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock", "org.kde.plasma.showdesktop"].forEach(function (type) {
    var w = p.addWidget(type);
    if (type === "org.kde.plasma.icontasks" && pins) { w.currentConfigGroup = ["General"]; w.writeConfig("launchers", pins.split(",")); }
});'
    sleep 2
fi
shell_stop
# wallpapers get no mouse events, so the stage is a desktop containment: swap it in for the folder view
if [ -n "$reset" ]; then
    awk '/^\[/{c = ($0 ~ /^\[Containments\]\[[0-9]+\]$/)} c && /^plugin=(org\.kde\.plasma\.folder|org\.kde\.desktopcontainment)$/{print "plugin=org.plectrum.stage"; next} {print}' "$CONF/$LAYOUT" >"$CONF/$LAYOUT.new" \
        && mv "$CONF/$LAYOUT.new" "$CONF/$LAYOUT"
fi
systemctl --user daemon-reload
systemctl --user enable plectrum-band.service >/dev/null 2>&1
systemctl --user restart plectrum-band.service
shell_start
# KWin caches its add-on list for the first seconds of a session, so check and ask again
for _ in $(seq 25); do
    e=$(busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects isEffectLoaded s plectrum_strike 2>/dev/null)
    s=$(busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting isScriptLoaded s plectrum_events 2>/dev/null)
    [ "$e$s" = "b trueb true" ] && break
    [ "$e" = "b true" ] || kwin_call /Effects org.kde.kwin.Effects loadEffect s plectrum_strike
    [ "$s" = "b true" ] || kwin_call /KWin org.kde.KWin reconfigure
    sleep 1
done
