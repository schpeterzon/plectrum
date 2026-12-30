#!/usr/bin/env bash
# Switches the running Plasma session over to Plectrum. install.sh runs this for you.
#   apply.sh [--skin NAME|FILE] [--keep-panel] [--reset-layout]
# With --skin it only changes the skin. --cursor-only goes back to the settings about the pointer.
# --prefs only does what the desktop's settings panel asks of KDE: pointer size, panel style and the mods.
# --taskbar puts Plectrum's taskbar in the place of KDE's. --at-login finishes an install that was cut short.
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"
keep= reset= only= skin= wait=
while [ $# -gt 0 ]; do
    case $1 in --skin) skin=${2:-}; only=1; shift ;; --keep-panel) keep=1 ;; --reset-layout) reset=1 ;; --cursor-only) only=cursor ;; --prefs) only=prefs ;; --taskbar) only=taskbar ;; --at-login) wait=1 ;; *) die "Unknown option: $1" ;; esac; shift
done
[ -z "$wait" ] || { for _ in $(seq 120); do in_plasma && break; sleep 0.5; done; sleep 3; }       # Plasma is still on its way
in_plasma || die "Run this inside a Plasma session."

# --- Plectrum's window effects stand in for KDE's, each with its own switch in band.conf
MOTION="fly:plectrum_fly:squash:magiclamp glide:plectrum_glide:slide:fadedesktop grow:plectrum_grow:fadingpopups:slidingpopups overview:plectrum_overview:overview"
motion() {      # settings, or (after KWin has read them) loaded
    local m key ours theirs e
    for m in $MOTION; do
        key=${m%%:*} m=${m#*:} ours=${m%%:*} theirs=${m#*:}; theirs=${theirs//:/ }
        if yes "$key"; then
            if [ "$1" = settings ]; then
                setk kwinrc "[Plugins]" "${ours}Enabled" true
                for e in $theirs; do setk kwinrc "[Plugins]" "${e}Enabled" false; done
            else
                for e in $theirs; do kwin_call /Effects org.kde.kwin.Effects unloadEffect s "$e"; done
                kwin_call /Effects org.kde.kwin.Effects loadEffect s "$ours"
            fi
        elif [ "$1" = settings ]; then
            setk kwinrc "[Plugins]" "${ours}Enabled" false
            for e in $theirs; do restore kwinrc "[Plugins]" "${e}Enabled"; done
        else
            kwin_call /Effects org.kde.kwin.Effects unloadEffect s "$ours"
            for e in $theirs; do kde_effect "$e"; done
        fi
    done
}
# the corners and edges that open KDE's overview open ours. Once: from then on System Settings > Screen Edges has the word
overview_corners() {
    local k v g
    yes overview && ! rawget kwinrc "[Effect-plectrum_overview]" BorderActivate >/dev/null || return 0
    for k in BorderActivate=7 TouchBorderActivate=; do
        v=$(kreadconfig6 --file kwinrc --group Effect-overview --key "${k%%=*}" --default "${k#*=}")
        g=$(kreadconfig6 --file kwinrc --group Effect-overview --key "Grid${k%%=*}")       # KDE's grid view had its own
        setk kwinrc "[Effect-plectrum_overview]" "${k%%=*}" "$v${v:+${g:+,}}$g"
    done
}

# --- the lock screen. KDE's locker takes its look from a shell package, and which one it is it learns from a variable. Only
# KWin gets that variable (ksmserver on X11), so Plasma itself never sees it, and it counts from the next login. A program
# KWin starts by a shortcut inherits it though: the link makes sure that Plasma, started again from there, finds your desktop.
lock_screen() {
    local u d=
    for u in plasma-kwin_wayland plasma-ksmserver; do
        d="$CONF/systemd/user/$u.service.d"
        if yes lock && [ -f "$DATA/plasma/shells/org.plectrum.lock/metadata.json" ]; then
            mkdir -p "$d"; printf '# Plectrum'"'"'s lock screen (the settings switch it off, plectrum uninstall removes it)\n[Service]\nEnvironment=PLASMA_DEFAULT_SHELL=org.plectrum.lock\n' >"$d/plectrum.conf"
        else rm -f "$d/plectrum.conf"; rmdir "$d" 2>/dev/null; fi
    done
    [ -e "$CONF/$LAYOUT" ] && [ ! -L "$CONF/$LOCK_LAYOUT" ] && ln -sf "$LAYOUT" "$CONF/$LOCK_LAYOUT"
    systemctl --user daemon-reload 2>/dev/null
}

# --- KDE's own apps in the skin's shapes, if somebody asks for it and Plasma has Union. The style is one file that reads
# KDE's and then ours; the colours come from the colour scheme, so a new skin has nothing to do here
union_style() {
    local from from_css to css
    if yes app_style no && from=$(union_breeze) && [ -f "$HOME_P/union/plectrum/contents/css/osu.css" ]; then
        case $from in */contents) to=$UNION_NEW css=contents/ from_css=$from/css/style.css ;; *) to=$UNION_OLD css= from_css=$from/style.css ;; esac
        [ -e "$to" ] && [ ! -f "$to/plectrum" ] && { say "You have a style of your own in $to, so KDE's apps keep it."; return 0; }
        union_forget
        mkdir -p "$to/$css"
        cp -r --no-preserve=mode "$from/images" "$to/$css" 2>/dev/null       # the tick and the dot: Union looks for them next to the style
        if [ -n "$css" ]; then mkdir -p "$to/${css}css"; cp "$HOME_P/union/plectrum/metadata.json" "$to/"; css=${css}css/; fi
        cp "$HOME_P/union/plectrum/contents/css/osu.css" "$to/$css"
        printf '/* Plectrum made this: KDE'"'"'s own style, then ours (the settings switch it off, plectrum uninstall removes it) */\n@import "%s";\n@import "osu.css";\n' "$from_css" >"$to/${css}style.css"
        : >"$to/plectrum"
        note kdeglobals "[KDE]" unionStyle; kwriteconfig6 --notify --file kdeglobals --group KDE --key unionStyle plectrum
        setk kdeglobals "[KDE]" widgetStyle Union
    elif noted kdeglobals "[KDE]" widgetStyle; then
        restore kdeglobals "[KDE]" widgetStyle
        kwriteconfig6 --notify --file kdeglobals --group KDE --key unionStyle breeze       # open apps hear of it
        restore kdeglobals "[KDE]" unionStyle
        union_forget
    fi
}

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
    motion settings
    overview_corners
    # where a dragged window will land. KWin keeps the one it started with, so ours shows from the next login on. Switched off, it makes way at once.
    lock_screen
    if yes snap_zone; then setk kwinrc "[Outline]" QmlPath plectrum/kwin/outline/outline.qml; else restore kwinrc "[Outline]" QmlPath; fi
    # Alt+Tab: KWin reads its choice again with the rest
    if yes switcher; then setk kwinrc "[TabBox]" LayoutName org.plectrum.windows; else restore kwinrc "[TabBox]" LayoutName; fi
    # KDE's popup for the volume, brightness and other keys: band/osd.py shows ours. Plasma 6.8 notices at once, older ones at the next login
    if yes osd; then
        note plasmarc "[OSD]" Enabled
        kwriteconfig6 --notify --file plasmarc --group OSD --key Enabled false
    elif noted plasmarc "[OSD]" Enabled; then
        kwriteconfig6 --notify --file plasmarc --group OSD --key Enabled true
        restore plasmarc "[OSD]" Enabled
    fi
    union_style
    refresh
    motion loaded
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

# --- the taskbar takes the place of KDE's, with the same pins. The file is edited while Plasma is away
take_bar() {    # the KDE widgets to replace; "all" for every panel, not only those that have Plectrum's widgets in them
    awk -v kinds=" $1 " -v all="${2:-}" '
        /^\[/ { split($0, h, /[][]+/); panel = h[3]; own = panel "/" h[5]
                kind = ($0 ~ /^\[Containments\]\[[0-9]+\]\[Applets\]\[[0-9]+\]$/) ? "applet" : ($0 ~ /^\[Containments\]\[[0-9]+\]\[Applets\]\[[0-9]+\]\[Configuration\]\[General\]$/) ? "settings" : "" }
        NR == FNR { if (kind == "applet" && /^plugin=org\.plectrum\./) ours[panel] = 1
                    if (kind == "applet" && $0 == "plugin=org.plectrum.tasks") has[panel] = 1
                    if (kind == "applet" && /^plugin=org\.kde\.plasma\./ && index(kinds, " " substr($0, 23) " ")) theirs[own] = 1; next }
        (own in theirs) && !(panel in has) && (all || panel in ours) && kind == "applet" && /^plugin=/ { print "plugin=org.plectrum.tasks"; next }
        (own in theirs) && !(panel in has) && (all || panel in ours) && kind == "settings" { sub(/^showOnlyCurrentScreen=/, "onlyScreen=") }
        { print }' "$CONF/$LAYOUT" "$CONF/$LAYOUT" >"$CONF/$LAYOUT.new" && [ -s "$CONF/$LAYOUT.new" ] && mv "$CONF/$LAYOUT.new" "$CONF/$LAYOUT"
    echo done >"$HOME_P/own-taskbar"
}
put_order() { local o; for o in $1; do case $o in [0-9]*=[0-9]*) write "$LAYOUT" "[Containments][${o%%=*}][General]" AppletOrder "${o#*=}" ;; esac; done; }
if [ "$only" = taskbar ]; then      # the button in the settings. No taskbar at all: it goes next to the launcher
    order=$(shell_out '
var bars = ["org.plectrum.tasks", "org.kde.plasma.icontasks", "org.kde.plasma.taskmanager"], home = null, bar = false;
panels().forEach(function (p) {
    p.widgets().forEach(function (w) { if (bars.indexOf(w.type) >= 0) bar = true; if (w.type === "org.plectrum.setlist" && !home) home = p; });
});
home = home || panels()[0];
if (!bar && home) {
    var t = home.addWidget("org.plectrum.tasks");
    home.currentConfigGroup = ["General"];
    var order = String(home.readConfig("AppletOrder", "")).split(";").filter(function (s) { return s !== "" && s !== String(t.id); }), at = -1;
    if (!order.length) order = home.widgets().map(function (w) { return String(w.id); }).filter(function (s) { return s !== String(t.id); });
    home.widgets().forEach(function (w) { if (w.type === "org.plectrum.setlist") at = order.indexOf(String(w.id)); });
    order.splice(at + 1, 0, String(t.id));
    print(home.id + "=" + order.join(";") + " ");
}')
    sleep 1
    shell_stop || die "Plasma did not stop, so the panel stays as it is. Log out and back in, then try again."
    put_order "$order"
    take_bar "icontasks taskmanager" all
    shell_start
    exit 0
fi

# --- build the look (an update keeps the skin you have)
look() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]) or "")' "$HOME_P/look.json" "$1" 2>/dev/null; }
if [ "$only" != cursor ]; then
    [ -n "$skin" ] || skin=$(look id)
    python3 "$HOME_P/band/skin.py" use "${skin:-default}" >/dev/null || { [ -z "$only" ] && python3 "$HOME_P/band/skin.py" use default >/dev/null; } || exit 1
fi
key=$(look key); [ -n "$key" ] || die "There is no skin yet. Run the installer again."
# a change of skin runs over the desktop as a wave (Wash.qml). KDE recolours the windows in one frame, so
# plectrum_strike keeps the old picture of them until everything is ready, then fades it out. KWin's own Blend Changes
# would lay the old desktop over the wave, so it waits outside meanwhile
wave() {
    [ "$only" = 1 ] && yes wave || return 0
    [ "$1" = go ] || kwin_call /Effects org.kde.kwin.Effects unloadEffect s blendchanges
    write kwinrc "[Effect-plectrum_strike]" Wave "$1 $(date +%s%N)"
    kwin_call /Effects org.kde.kwin.Effects reconfigureEffect s plectrum_strike
    [ "$1" = hold ] || kde_effect blendchanges
}
trap 'wave go' EXIT
wave hold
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
trap - EXIT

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
for e in scale glide fade plectrum_strike plectrum_fly plectrum_glide plectrum_grow plectrum_overview; do kwin_call /Effects org.kde.kwin.Effects unloadEffect s $e; done     # ours too: an update brings new ones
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
    : >"$HOME_P/panel-2"; echo done >"$HOME_P/own-taskbar"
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
shell_stop || die "Plasma did not stop, so its panels were left alone. Log out and back in, and Plectrum does the rest."
put_order "$order"
rm -rf "$HOME_P/wallpapers" "$HOME_P/finish" "$DATA"/aurorae/themes/plectrum-{sunburst,surf,midnight,bubblegum} "$DATA"/{color-schemes,konsole}/Plectrum{Sunburst,Surf,Midnight,Bubblegum}.*
# wallpapers get no mouse events, so the stage is a desktop containment: swap it in for the folder view, on every
# screen (the other screens show songs, a leaderboard or the visualiser). Once more for those who had it before that.
if [ -n "$reset" ] || [ ! -f "$HOME_P/stage-everywhere" ]; then
    awk '/^\[/{c = ($0 ~ /^\[Containments\]\[[0-9]+\]$/)} c && /^plugin=(org\.kde\.plasma\.folder|org\.kde\.desktopcontainment)$/{print "plugin=org.plectrum.stage"; next} {print}' "$CONF/$LAYOUT" >"$CONF/$LAYOUT.new" \
        && mv "$CONF/$LAYOUT.new" "$CONF/$LAYOUT"
    : >"$HOME_P/stage-everywhere"
fi
# the taskbar came later as well. Once, so whoever puts KDE's back keeps it. (An empty mark is from the first version,
# which made it before it knew whether it had worked.)
[ -s "$HOME_P/own-taskbar" ] || [ -n "$keep" ] || [ ! -f "$CONF/$LAYOUT" ] || take_bar icontasks
# screens plugged in later get it too: Plasma takes the desktop for a new screen from the global theme. Only the
# name is set, nothing of the theme is applied (uninstall puts the old name back)
setk kdeglobals "[KDE]" LookAndFeelPackage org.plectrum.desktop
# the other screens get a slim panel of their own, unless the panels are yours (--keep-panel)
if [ -n "$keep" ]; then : >"$HOME_P/keep-panel"; else rm -f "$HOME_P/keep-panel"; fi
systemctl --user daemon-reload
systemctl --user enable plectrum-band.service >/dev/null 2>&1
systemctl --user restart plectrum-band.service
shell_start
rm -f "$CONF/autostart/plectrum-setup.desktop"      # that was all of it, see install.sh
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
