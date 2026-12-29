#!/usr/bin/env bash
# Switches the running Plasma session over to Plectrum. install.sh runs this for you.
#   apply.sh [--skin NAME|FILE] [--keep-panel] [--reset-layout]
# With --skin it only changes the skin. --cursor-only goes back to the settings about the pointer.
# --prefs only does what the desktop's settings panel asks of KDE: pointer size, panel style and the mods.
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
keep= reset= only= skin=
while [ $# -gt 0 ]; do
    case $1 in --skin) skin=${2:-}; only=1; shift ;; --keep-panel) keep=1 ;; --reset-layout) reset=1 ;; --cursor-only) only=cursor ;; --prefs) only=prefs ;; *) die "Unknown option: $1" ;; esac; shift
done
in_plasma || die "Run this inside a Plasma session."

# --- what the settings panel asks of KDE (band.conf): runs after a full apply too
prefs() {
    local mods size base t big small anim
    mods=",$(conf mods | tr -d ' ' | tr '[:lower:]' '[:upper:]'),"
    on() { case $mods in *",$1,"*) return 0 ;; esac; return 1; }
    # the pointer: your size, one step bigger with Easy
    size=$(conf cursor_size 0); case $size in 24|32|48|64|96) ;; *) size= ;; esac
    if [ -n "$size" ] || on EZ; then
        base=${size:-$(awk -F'\t' '$1=="kcminputrc" && $2=="[Mouse]" && $3=="cursorSize" {sub(/^=/, "", $4); print $4; exit}' "$UNDO" 2>/dev/null)}
        case $base in ""|-) base=$(rawget kcminputrc "[Mouse]" cursorSize || echo 24) ;; esac
        if on EZ; then case $base in 24) base=32 ;; 32) base=48 ;; 48) base=64 ;; 64) base=96 ;; *) base=$((base * 3 / 2)) ;; esac; fi
        setk kcminputrc "[Mouse]" cursorSize "$base"
    else
        restore kcminputrc "[Mouse]" cursorSize
    fi
    plasma-apply-cursortheme "$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme --default Plectrum)" >/dev/null 2>&1
    # animations: Easy slows them, Double Time speeds them up
    anim=; on EZ && anim=1.6; on DT && anim=0.5; on EZ && on DT && anim=0.8
    if [ -n "$anim" ]; then setk kdeglobals "[KDE]" AnimationDurationFactor "$anim"; else restore kdeglobals "[KDE]" AnimationDurationFactor; fi
    # type: bigger with Easy
    t=",-1,5,500,0,0,0,0,0,0,0,0,0,0,1" big=10.5 small=8.5
    on EZ && big=12.5 small=10.5
    setk kdeglobals "[General]" font "Quicksand,$big$t"
    setk kdeglobals "[General]" menuFont "Quicksand,$big$t"
    setk kdeglobals "[General]" toolBarFont "Quicksand,$big$t"
    setk kdeglobals "[General]" smallestReadableFont "Quicksand,$small$t"
    setk kdeglobals "[WM]" activeFont "Quicksand,$big,-1,5,700,0,0,0,0,0,0,0,0,0,0,1"
    # Flashlight: only the window you are using stays lit (the plectrum_strike effect does it)
    if on FL; then setk kwinrc "[Effect-plectrum_strike]" Flashlight true; else restore kwinrc "[Effect-plectrum_strike]" Flashlight; fi
    refresh
    busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 3 0 2>/dev/null       # settings, animation speed among them
    kwin_call /Effects org.kde.kwin.Effects reconfigureEffect s plectrum_strike
    # the panels with Plectrum's widgets in them: their style, and Hidden hides them until the pointer touches the edge
    in_plasma || return 0
    local remembered
    remembered=$(shell_out "
var style = '$(conf panel slim)', hidden = $(on HD && echo true || echo false), before = {};
'$(cat "$HOME_P/panel-hiding" 2>/dev/null | tr '\n' ' ')'.split(' ').forEach(function (kv) { var i = kv.indexOf('='); if (i > 0) before[kv.slice(0, i)] = kv.slice(i + 1); });
var styled = '$(cat "$HOME_P/panel-style" 2>/dev/null)', out = [];
panels().forEach(function (p) {
    var types = p.widgets().map(function (w) { return w.type; });
    if (!types.some(function (t) { return t.indexOf('org.plectrum.') === 0; })) return;
    var main = types.indexOf('org.plectrum.setlist') >= 0, id = String(p.id);
    if (style !== styled) {
        p.floating = style === 'floating';     // before the height: the other way round, Plasma keeps the floating gap free
        p.height = 2 * Math.floor(gridUnit * (main ? (style === 'toolbar' ? 3.3 : 2.4) : (style === 'toolbar' ? 2.6 : 1.8)) / 2);
    }
    if (hidden) {
        if (!(id in before)) before[id] = String(p.hiding);
        p.hiding = 'autohide';
    } else if (id in before) {
        p.hiding = before[id];
        delete before[id];
    }
});
for (var k in before) out.push(k + '=' + before[k]);
print(out.join(' '));")
    if [ -n "$remembered" ]; then printf '%s\n' $remembered >"$HOME_P/panel-hiding"; else rm -f "$HOME_P/panel-hiding"; fi
    conf panel slim >"$HOME_P/panel-style"
}
[ "$only" = prefs ] && { prefs; exit 0; }
rm -f "$CONF/autostart/plectrum-setup.desktop"

# --- build the look (an update keeps the skin you have)
look() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]) or "")' "$HOME_P/look.json" "$1" 2>/dev/null; }
if [ "$only" != cursor ]; then
    [ -n "$skin" ] || skin=$(look id)
    python3 "$HOME_P/band/skin.py" use "${skin:-default}" >/dev/null || { [ -z "$only" ] && python3 "$HOME_P/band/skin.py" use default >/dev/null; } || exit 1
fi
key=$(look key); [ -n "$key" ] || die "There is no skin yet. Run the installer again."
pointer=$(look skinCursor)
grep -qsiE '^ *skin_cursor *= *(no|off|false|0)' "$CONF/plectrum/band.conf" && pointer=
note kcminputrc "[Mouse]" cursorTheme
plasma-apply-cursortheme "${pointer:-Plectrum}" >/dev/null 2>&1 || write kcminputrc "[Mouse]" cursorTheme "${pointer:-Plectrum}"
[ "$only" = cursor ] && exit 0

# --- colours and window frames
old=$(rawget kdeglobals "[General]" ColorScheme || kreadconfig6 --file kdeglobals --group General --key ColorScheme --default BreezeLight)
[ -f "$HOME_P/old-scheme" ] || { echo "$old" >"$HOME_P/old-scheme"; rawget kdeglobals "[General]" ColorScheme >/dev/null || : >"$HOME_P/old-scheme.unset"; }
[ -f "$HOME_P/old-global" ] || kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage --default org.kde.breeze.desktop >"$HOME_P/old-global"
[ -n "$(rawget kdeglobals "[General]" AccentColor)" ] && { note kdeglobals "[General]" AccentColor; unset_key kdeglobals "[General]" AccentColor; }
plasma-apply-colorscheme "Plectrum$key" >/dev/null 2>&1 || say "Could not switch the colour scheme; pick Plectrum$key in System Settings."
setk kwinrc "[org.kde.kdecoration2]" library org.kde.kwin.aurorae
setk kwinrc "[org.kde.kdecoration2]" theme "__aurorae__svg__plectrum-$key"
setk kwinrc "[org.kde.kdecoration2]" BorderSize Normal
setk kwinrc "[org.kde.kdecoration2]" BorderSizeAuto false
img=$(look lock)
setk kscreenlockerrc "[Greeter]" WallpaperPlugin org.kde.image
setk kscreenlockerrc "[Greeter][Wallpaper][org.kde.image][General]" Image "$img"
setk kscreenlockerrc "[Greeter][Wallpaper][org.kde.image][General]" PreviewImage "$img"
before=$(rawget konsolerc "[Desktop Entry]" DefaultProfile || true)
parent="FALLBACK/"; [ -n "$before" ] && [ "$before" != Plectrum.profile ] && [ -f "$DATA/konsole/$before" ] && parent="$DATA/konsole/$before"
[ "$before" = Plectrum.profile ] && parent=$(sed -n 's/^Parent=//p' "$DATA/konsole/Plectrum.profile" 2>/dev/null)
mkdir -p "$DATA/konsole"
printf '[Appearance]\nColorScheme=%s\n\n[General]\nName=Plectrum\nParent=%s\n' "Plectrum$key" "${parent:-FALLBACK/}" >"$DATA/konsole/Plectrum.profile"
setk konsolerc "[Desktop Entry]" DefaultProfile Plectrum.profile
# kitty and zsh read the skin's colours from $HOME_P/terminal (band/theme.py writes them); hook them up once
# (kitty even if it is not here yet, so it looks right when you install it later)
k="$CONF/kitty/kitty.conf"
mkdir -p "$CONF/kitty"
[ -e "$k" ] || { : >"$k"; : >"$HOME_P/kitty.made"; }
grep -qsxF "include $HOME_P/terminal/kitty.conf" "$k" \
    || printf '\n%s\ninclude %s\n' "# plectrum: the colours of your osu! skin (plectrum uninstall removes these lines)" "$HOME_P/terminal/kitty.conf" >>"$k"
pkill -USR1 -x kitty 2>/dev/null        # open windows read their settings again
z="${ZDOTDIR:-$HOME}/.zshrc"
if [ -e "$z" ] || [ "$(basename "$(getent passwd "$(id -un)" | cut -d: -f7)")" = zsh ]; then
    if [ ! -e "$z" ]; then
        printf '# Made by Plectrum because there was no .zshrc. Add your own lines anywhere.\n[ -r "%s" ] && source "%s"  # plectrum\n' "$HOME_P/shell/basics.zsh" "$HOME_P/shell/basics.zsh" >"$z"
        : >"$HOME_P/zshrc.made"
    fi
    grep -qsF "$HOME_P/shell/plectrum.zsh" "$z" || printf '[ -r "%s" ] && source "%s"  # plectrum\n' "$HOME_P/shell/plectrum.zsh" "$HOME_P/shell/plectrum.zsh" >>"$z"
fi
if [ -f "$HOME_P/terminal.wanted" ] && have kitty; then      # install.sh --terminal
    setk kdeglobals "[General]" TerminalApplication kitty
    setk kdeglobals "[General]" TerminalService kitty.desktop
fi
busctl --user call org.plectrum.Band /org/plectrum/Band org.plectrum.Band Skin >/dev/null 2>&1     # desktop, launcher and sounds
if [ -n "$only" ]; then refresh; exit 0; fi

# --- style, type, splash, sound
note plasmarc "[Theme]" name
plasma-apply-desktoptheme plectrum >/dev/null 2>&1 || write plasmarc "[Theme]" name plectrum
# the panel's status icons (volume, network, battery...) in osu!'s style; every other icon from the theme you had
if [ -d "$DATA/icons/plectrum-panel/status" ]; then
    was=$(kreadconfig6 --file kdeglobals --group Icons --key Theme --default breeze)
    if [ "$was" = plectrum-panel ]; then was=$(cat "$HOME_P/old-icons" 2>/dev/null || echo breeze); else echo "$was" >"$HOME_P/old-icons"; fi
    up=$was; for t in breeze hicolor; do case ",$up," in *",$t,"*) ;; *) up="$up,$t" ;; esac; done
    printf '[Icon Theme]\nName=Plectrum\nComment=osu!-style panel icons, and %s for the rest\nInherits=%s\nFollowsColorScheme=true\nDirectories=status\n\n[status]\nSize=22\nMinSize=8\nMaxSize=512\nType=Scalable\nContext=Status\n' \
        "$was" "$up" >"$DATA/icons/plectrum-panel/index.theme"
    setk kdeglobals "[Icons]" Theme plectrum-panel
    icons_changed plectrum-panel
fi
# folders open in Dolphin, as KDE means them to
if have dolphin && have xdg-mime; then
    fm=$(xdg-mime query default inode/directory 2>/dev/null)
    [ -f "$HOME_P/old-filemanager" ] || echo "$fm" >"$HOME_P/old-filemanager"
    [ "$fm" = org.kde.dolphin.desktop ] || xdg-mime default org.kde.dolphin.desktop inode/directory
fi
setk ksplashrc "[KSplash]" Engine KSplashQML
setk ksplashrc "[KSplash]" Theme org.plectrum.desktop
setk kdeglobals "[Sounds]" Theme plectrum
setk plasma_workspace.notifyrc "[Event/startkde]" Action ""         # Plectrum plays its own hello and goodbye
setk plasma_workspace.notifyrc "[Event/exitkde]" Action ""

# --- windows
setk kwinrc "[Plugins]" plectrum_strikeEnabled true
setk kwinrc "[Plugins]" plectrum_eventsEnabled true
for e in scale glide fade; do setk kwinrc "[Plugins]" ${e}Enabled false; done
# wobbly windows, tuned like osu!'s elastic menus: a quick springy jiggle while you drag that settles fast,
# a finer mesh so the bend stays smooth, and no wobble while resizing (the far edge flapping looks like lag)
setk kwinrc "[Plugins]" wobblywindowsEnabled true
for kv in Stiffness=12 Drag=82 MoveFactor=14 XTesselation=30 YTesselation=30 MoveWobble=true ResizeWobble=false; do
    setk kwinrc "[Effect-wobblywindows]" "${kv%%=*}" "${kv#*=}"
done
kwin_call /Scripting org.kde.kwin.Scripting unloadScript s plectrum_events     # an update brings a new one: load it again
refresh
for e in scale glide fade; do kwin_call /Effects org.kde.kwin.Effects unloadEffect s $e; done
for e in plectrum_strike wobblywindows; do kwin_call /Effects org.kde.kwin.Effects loadEffect s $e; kwin_call /Effects org.kde.kwin.Effects reconfigureEffect s $e; done

# Alt+Space opens Plectrum's search bar: KRunner keeps Alt+F2 and the Search key
[ "$(python3 "$HOME_P/band/keys.py" take 2>/dev/null)" = taken ] && : >"$HOME_P/took-alt-space"

# --- the stage and the panel (an update leaves them as you have them)
[ -f "$HOME_P/layout.before" ] || { cp "$CONF/$LAYOUT" "$HOME_P/layout.before"; cp "$CONF/plasmashellrc" "$HOME_P/views.before"; reset=1; } 2>/dev/null
if [ -n "$reset" ] && [ -z "$keep" ]; then
    shell_js '
var pins = "";
panels().forEach(function (p) {
    p.widgets().forEach(function (w) {
        if (["org.plectrum.tasks", "org.kde.plasma.icontasks", "org.kde.plasma.taskmanager"].indexOf(w.type) >= 0) { w.currentConfigGroup = ["General"]; pins = pins || String(w.readConfig("launchers", "")); }
    });
    p.remove();
});
var p = new Panel;
p.location = "top";
p.height = 2 * Math.floor(gridUnit * 2.4 / 2);
p.floating = false;
// KDE pins some apps that not everybody has, and a pin without its app is an empty icon
pins = pins.split(",").filter(function (u) { return u && (u.indexOf("applications:") !== 0 || applicationExists(u.slice(13))); });
["org.plectrum.setlist", "org.plectrum.tasks", "org.kde.plasma.panelspacer", "org.plectrum.strings", "org.plectrum.finder", "org.kde.plasma.systemtray", "org.plectrum.clock"].forEach(function (type) {
    var w = p.addWidget(type);
    if (type === "org.plectrum.tasks" && pins.length) { w.currentConfigGroup = ["General"]; w.writeConfig("launchers", pins); }
    if (type === "org.plectrum.finder") w.globalShortcut = "Alt+Space";
});'
    sleep 2
    : >"$HOME_P/panel-2"; : >"$HOME_P/own-taskbar"
fi
# the clock, calendar and search bar came later: put them into a panel made before them, once.
# Plasma keeps its own idea of the order while it runs, so the order is written after it stops.
order=
if [ ! -f "$HOME_P/panel-2" ] && [ -z "$keep" ]; then
    order=$(shell_out '
panels().forEach(function (p) {
    var ws = p.widgets(), has = {};
    ws.forEach(function (w) { has[w.type] = w; });
    if (!has["org.plectrum.setlist"]) return;
    p.currentConfigGroup = ["General"];
    var order = String(p.readConfig("AppletOrder", "")).split(";").filter(function (s) { return s !== ""; });
    if (!order.length) order = ws.map(function (w) { return String(w.id); });
    if (!has["org.plectrum.clock"] && has["org.kde.plasma.digitalclock"]) {
        var old = has["org.kde.plasma.digitalclock"], c = p.addWidget("org.plectrum.clock"), i = order.indexOf(String(old.id));
        if (i >= 0) order[i] = String(c.id); else order.push(String(c.id));
        old.remove();
    }
    if (!has["org.plectrum.finder"]) {
        var f = p.addWidget("org.plectrum.finder"), t = has["org.kde.plasma.systemtray"], j = t ? order.indexOf(String(t.id)) : -1;
        f.globalShortcut = "Alt+Space";
        if (j >= 0) order.splice(j, 0, String(f.id)); else order.push(String(f.id));
    }
    print(p.id + "=" + order.join(";") + " ");
});')
    sleep 1
    : >"$HOME_P/panel-2"
fi
shell_stop
for o in $order; do case $o in [0-9]*=[0-9]*) write "$LAYOUT" "[Containments][${o%%=*}][General]" AppletOrder "${o#*=}" ;; esac; done
rm -rf "$HOME_P/wallpapers" "$HOME_P/finish" "$DATA"/aurorae/themes/plectrum-{sunburst,surf,midnight,bubblegum} "$DATA"/{color-schemes,konsole}/Plectrum{Sunburst,Surf,Midnight,Bubblegum}.*
# wallpapers get no mouse events, so the stage is a desktop containment: swap it in for the folder view, on every
# screen (the other screens show songs, a leaderboard or the visualiser). Once more for those who had it before that.
if [ -n "$reset" ] || [ ! -f "$HOME_P/stage-everywhere" ]; then
    awk '/^\[/{c = ($0 ~ /^\[Containments\]\[[0-9]+\]$/)} c && /^plugin=(org\.kde\.plasma\.folder|org\.kde\.desktopcontainment)$/{print "plugin=org.plectrum.stage"; next} {print}' "$CONF/$LAYOUT" >"$CONF/$LAYOUT.new" \
        && mv "$CONF/$LAYOUT.new" "$CONF/$LAYOUT"
    : >"$HOME_P/stage-everywhere"
fi
# the taskbar came later as well: it takes the place of KDE's in the panels that have Plectrum's widgets in them, with
# the same pins. Once, so whoever puts KDE's back keeps it.
if [ ! -f "$HOME_P/own-taskbar" ] && [ -z "$keep" ] && [ -f "$CONF/$LAYOUT" ]; then
    awk '
        /^\[/ { split($0, h, /[][]+/); panel = h[3]; own = panel "/" h[5]
                kind = ($0 ~ /^\[Containments\]\[[0-9]+\]\[Applets\]\[[0-9]+\]$/) ? "applet" : ($0 ~ /^\[Containments\]\[[0-9]+\]\[Applets\]\[[0-9]+\]\[Configuration\]\[General\]$/) ? "settings" : "" }
        NR == FNR { if (kind == "applet" && /^plugin=org\.plectrum\./) ours[panel] = 1; if (kind == "applet" && $0 == "plugin=org.kde.plasma.icontasks") theirs[own] = 1; next }
        (panel in ours) && (own in theirs) && kind == "applet" && /^plugin=/ { print "plugin=org.plectrum.tasks"; next }
        (panel in ours) && (own in theirs) && kind == "settings" { sub(/^showOnlyCurrentScreen=/, "onlyScreen=") }
        { print }' "$CONF/$LAYOUT" "$CONF/$LAYOUT" >"$CONF/$LAYOUT.new" && [ -s "$CONF/$LAYOUT.new" ] && mv "$CONF/$LAYOUT.new" "$CONF/$LAYOUT"
    : >"$HOME_P/own-taskbar"
fi
# screens plugged in later get it too: Plasma takes the desktop for a new screen from the global theme. Only the
# name is set, nothing of the theme is applied (uninstall puts the old name back)
setk kdeglobals "[KDE]" LookAndFeelPackage org.plectrum.desktop
# the other screens get a slim panel of their own, unless the panels are yours (--keep-panel)
if [ -n "$keep" ]; then : >"$HOME_P/keep-panel"; else rm -f "$HOME_P/keep-panel"; fi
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

# the settings panel's share: pointer size, type, panel style and the mods
prefs
