# Plectrum guide

[← Back to the animated tour](../README.md)

[Install](#install) · [NixOS](#nixos) · [Controls](#use-it) · [Displays](#more-than-one-screen) · [Music sources](#music-from-other-apps) · [Skins](#skins) · [Mods](#mods) · [Terminal](#terminal) · [Configuration](#change-things) · [Privacy and behaviour](#good-to-know) · [Undo](#undo) · [Credits](#licence)

## Install

Works on **CachyOS/Arch**, **Fedora** (also the image-based ones: Bazzite, Kinoite, Aurora), **Debian 13** and **NixOS** (see [NixOS](#nixos)), with KDE Plasma 6.3 or newer.

```sh
curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh
```

The [bootstrap script](../site/install.sh) downloads the main branch from GitHub and runs [install.sh](../install.sh). Run it as your usual user. To pass options, put them after `sh -s --`.

```sh
curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh -s -- --terminal --skin ~/Downloads/MySkin.osk
```

You can also install from a checkout.

```sh
git clone https://github.com/schpeterzon/plectrum
cd plectrum
./install.sh
```

Then log out and back in once. The script asks for `sudo` to install a few packages (mpv, Pillow and some libraries). On Bazzite, Kinoite and Aurora it adds only what the image lacks, with `rpm-ostree`; if they can only arrive with the next boot, it says so: restart and run it again.

It also gets you **osu!lazer**. If you don't have it, the script downloads ppy's own build (the AppImage from [osu!'s GitHub releases](https://github.com/ppy/osu/releases), about 190 MB) to `~/Applications/osu.AppImage` and puts it in the launcher as *osu!*. If you have it already, it brings it up to date:

- **An AppImage** (in `~/Applications`, `~/AppImages`, `~/Downloads` or wherever a launcher entry points): replaced by ppy's newest release, in the same place.
- **The Flatpak** (`sh.ppy.osu`): updated with `flatpak update`.
- **A distro package** (AUR, nixpkgs): it only tells you if there is a newer version, since your package manager owns it.

osu!lazer then updates itself whenever it starts. `plectrum osu` does the same check any time. If the osu!lazer download fails, Plectrum finishes installing. Run `plectrum osu` to retry.

To update, press *Update* in the settings: it is there when GitHub has something newer than you do (see [Change things](#change-things)). `plectrum update` does the same, and so does running the install line again (or `git pull` and `./install.sh` in your clone).

| Option | Effect |
|---|---|
| `--skin FILE` | Start with this osu! skin (`.osk`, `.zip` or a skin folder) |
| `--taps` | A hit sound for every key you press, and a combo counter |
| `--terminal` | Also install kitty and zsh, make zsh your shell and kitty KDE's terminal (see [Terminal](#terminal)) |
| `--login-screen` | The login screen gets your skin's circle too (see [From login to lock](#from-login-to-lock)). It needs SDDM and asks for `sudo`. |
| `--keep-panel` | Leave your panels alone, and give other screens no panel of their own |
| `--reset-layout` | Set up the panel and desktop again. A normal re-run updates Plectrum and leaves your layout as it is. |
| `--no-osu` | Don't install or update osu!lazer |
| `--no-deps` | Skip package installation. On NixOS, reuse the existing environment if present. |

### NixOS

Turn on Plasma 6 in `configuration.nix` (`services.desktopManager.plasma6.enable = true;`), then use the same line as everywhere else. NixOS has no packages to install, so instead the script builds what Plectrum needs (Python with its libraries, mpv and a few small tools) with Nix, from your system's nixpkgs, into `~/.local/share/plectrum/env`. On a system with flakes and no channels, it takes nixpkgs from the flake registry. It needs no `sudo` and adds nothing to your system or your profile. Running the line again updates that too, and after `plectrum uninstall` the next garbage collection frees the space.

Three options and osu!lazer touch the system, and on NixOS those belong in `configuration.nix`:

- **osu!lazer** can't run as a downloaded AppImage on NixOS. nixpkgs has ppy's build as `osu-lazer-bin`, marked unfree, so allow that one package:

  ```nix
  environment.systemPackages = [ pkgs.osu-lazer-bin ];
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "osu-lazer-bin" ];
  ```

- `--taps`: the typing service is a NixOS module.

  ```nix
  imports = [ "${builtins.fetchTarball "https://github.com/schpeterzon/plectrum/archive/main.tar.gz"}/nix/taps.nix" ];
  services.plectrum-taps = { enable = true; user = "you"; };
  ```

  With flakes, add the input `plectrum.url = "github:schpeterzon/plectrum";` and put `plectrum.nixosModules.default` in your modules. Then run `sudo nixos-rebuild switch`.
- `--login-screen`: the theme for SDDM is a NixOS module as well (with flakes, `plectrum.nixosModules.login`).

  ```nix
  imports = [ "${builtins.fetchTarball "https://github.com/schpeterzon/plectrum/archive/main.tar.gz"}/nix/login.nix" ];
  services.plectrum-login = { enable = true; user = "you"; };
  ```

- `--terminal`: kitty, zsh and your login shell come from `configuration.nix`. The script tells you what to add if they are missing:

  ```nix
  environment.systemPackages = with pkgs; [ kitty zsh-syntax-highlighting zsh-autosuggestions ];
  programs.zsh.enable = true;
  users.users.you.shell = pkgs.zsh;
  ```

## Use it

![Plectrum home screen](home.jpg)

![The menu with the player card, an osu! song in the music list, apps, leaving, settings, the panel player, the volume meters, and kiai time on an osu! song's background](tour.jpg)

| Control | What it does |
|---|---|
| **The circle** | Click it to open the menu. Drag it and it springs back. While music plays, bars in the skin's colours dance around it, it gives a little on every beat, triangles fly off, and the edges of the screen flash once a bar. |
| **Player card** | Top left, as in osu!'s menu: your picture and name, the time you have spent at this desktop, the songs you played and a level that grows with that time (level 2 after half an hour, 3 after two hours, 5 after eight). Under it: how many songs you have, and how long Plasma has been running. Click it to change your picture and name. |
| **Menu** | apps, files, web, music, leave and settings. The keys 1–6 pick them too. |
| **Meta key** | The app launcher. Type to search, use the arrows or the mouse, and press Enter. Tab switches category, F2 picks something at random, and right-click shows what you can do with an app: its own actions and recent files, Pin to the taskbar and Edit Application…. Drag the scroll bar at the right edge to move through a long list. A row under the pointer slides out, lights up and clicks, like a song in osu!. |
| **Music** | Your songs as a list, with their covers and tabs for where they come from (see [Music from other apps](#music-from-other-apps)). Your Music folder is in it by itself; add others, like `/mnt/music`, under *Music* in the settings. Click a song to play it. Tab switches source, F2 picks one at random. A scroll bar at the right edge shows where you are in a long list: drag it, or click along it to jump there. A song from an osu! beatmap shows what osu!'s song select shows: its background behind the list (and on the desktop while it plays), who mapped it, its tempo, its hardest difficulty and that difficulty's circle size, HP drain, accuracy and approach rate. It starts playing at the beatmap's preview point. |
| **osu! songs on the desktop** | A song from a beatmap beats to the map's own timing, not a guess. In its kiai time the circle flashes on every beat, throws triangles, the triangles behind it speed up, and the screen's edges flash left and right in turn. |
| **Leave** | Restart and Shut down only happen if you hold the button. Lock, sleep and log out are below them. Your day comes up as a results screen first (see [From login to lock](#from-login-to-lock)). However you leave, even from KDE's own menus, a voice says "see you next time!", and it says "welcome back!" when you log in. |
| **Now playing** | The song at the top right. Point at it and buttons drop down: previous, play or pause, next and the music list. Click the line under the title to jump in the song. |
| **Volume** | Scroll anywhere on the desktop and osu!'s volume meters come in from the left. Scroll over *music* or *effects* to change those instead of the speakers, and click the big one to mute. The volume, brightness and other keys show a ring over every window (see [Popups](#popups)). |
| **Panel player** | Click to open, middle-click to pause, scroll to change song. When more than one app has a song loaded, pick which one it controls at the top. |
| **Search** | Alt+Space, or the magnifier in the panel, drops a search bar from the top of the screen. It finds apps, files, settings and sums (type `=12*7`). Enter opens the top result, the arrows pick another, Esc closes it. On a sum, Enter copies the answer. KDE's own search keeps Alt+F2. |
| **Clock** | The panel clock has a small clock face and shows how long you have been here. Click it for the time with seconds and a calendar: today is a hit circle, the arrows or the mouse wheel change month, and clicking the month's name comes back to today. |
| **Taskbar** | Your pinned apps and open windows, in one of four styles: hit circles, a slider with a ball that rolls to the window in front, slanted plates with titles, or just the icons. An approach circle closes in while an app starts, a second and third window count up like a combo (2x, 3x), and the window in front moves with the beat. See [The taskbar](#the-taskbar). |
| **Panel** | Dark like osu!'s toolbar. Volume, network, battery, brightness, notifications and the other tray icons are drawn in the same style and take the skin's colours. |
| **Windows** | They spring up when they open and drop away when they close. Grab one by its title bar and it lifts a little and wobbles as you swing it, then settles back with a small bounce when you let go. Resizing stays steady. See [Windows](#windows) for the rest. |
| **Files** | Meta+E opens Dolphin, and folders from other apps open in it too. It takes the skin's colours and plays the window sounds. |
| **Keyboard on the desktop** | Space plays or pauses, Enter opens the menu, Esc goes back. Z, X, C, V and B are previous, play (from the start if it is already playing), pause, stop and next, as in osu!'s menu. |

It follows any player: Spotify, browsers, anything with media controls. With nothing else running it plays your Music folder, and it fades out and pauses as soon as another app starts playing.

![The search bar and the panel clock's calendar](panel.jpg)

### The taskbar

![The taskbar settings, the four styles and the live pictures of an app's windows](taskbar.jpg)

| Do this | What happens |
|---|---|
| **Click an app** | Opens it, brings it to the front, or minimises it if it is in front already. With several windows, each click goes to the next one, starting with the one you used last. Shift-click opens another window. |
| **Point at it** | Shows live pictures of its windows. Point at a picture and the other windows turn to glass; click it to go there, or its cross to close it. An app that plays something gets previous, pause and next there too. |
| **Scroll** | Goes from window to window. |
| **Middle-click** | Opens another window. It can close the window instead. |
| **Right-click** | Recent files, the app's own actions, a new window, pin, move to another desktop, minimise, maximise, keep above, full screen and close. |
| **Drag it** | Puts your apps in a new order. |
| **Drop a file on it** | Opens the file with that app. |
| **Meta+1 to Meta+9** | Opens or switches to that app. *Numbers* in the settings shows which is which. |

A red badge is an app's own unread count, and a ring round the icon is the progress of a copy or a download. When an app wants your attention, approach circles close in on it.

*Taskbar* in the settings has the style, the colours (the skin's combo, the accent, or each app's own), the size, window titles, whether it sits at the start or in the middle, and a switch for each of the things above. For a taskbar on another panel or screen, right-click that panel, *Add Widgets*, *Plectrum Taskbar*.

### Windows

![Alt+Tab: the open windows as a song select, with a live picture of the one you are on](switcher.jpg)

| Do this | What happens |
|---|---|
| **Alt+Tab** | Your open windows as osu!'s song select: a row for each, and a live picture of the one you are on. Tab or the arrows move, Shift+Tab goes back, F2 picks one at random, Del closes it, Esc stays where you were. Let go of Alt to switch. The wheel and the mouse work too. |
| **Minimise** | The window shrinks into its hit circle on the taskbar, and comes out of it again. |
| **Drag to an edge or a corner** | A zone in your accent colour shows where the window will land and says so (*Right half*, *Top left quarter*). It lands with a small bounce. |
| **Change virtual desktop** | The windows slide past, one a little after the other, and a pill with the desktops' numbers shows where you are. |
| **Open a menu, a popup or a tooltip** | It grows out of the thing you clicked. |
| **Wear another skin** | The new colours run over the desktop as a wave, from the point where you picked the skin. |

![A window bending as it is dragged across the desktop](wobble.jpg)

*Windows* in the settings has a switch for each of these. Off gives you KDE's own way of doing it.

**The overview**

![The overview: seven windows as beatmap cards, with a search field and the desktops above them](overview.jpg)

**Meta+W**, the top left corner of the screen, or four fingers up on a touchpad shows every window as a beatmap card with its live picture as the cover, also minimised ones and those on other desktops. If you changed that key or corner in KDE's settings, yours opens it. *System Settings*, *Screen Edges* lists it as *Plectrum Overview*.

| Do this | What happens |
|---|---|
| **Type** | Only the windows whose title or app matches stay. Esc clears the search, and once more closes the overview. |
| **Arrows and Enter, or a click** | Goes to that window: its card grows back into it. F2 picks one at random. |
| **Drag a card onto a desktop** | Moves the window there. On the *+* it gets a new desktop, and you can drop it on another screen too. |
| **Click a desktop, or Tab** | Shows only the windows on it. A second click goes there. Its cross removes the desktop. |
| **Del, middle-click or the card's cross** | Closes the window. |

**KDE's apps in your skin:** *Buttons and switches like osu!lazer's*, also under *Windows*, draws the buttons, switches, sliders and fields of Dolphin, System Settings and the others like osu!lazer's, in your skin's colours. It needs Union, KDE's new style engine, which comes with Plasma 6.7 and newer (some systems have it as a package called `union`), and is off until you switch it on.

### Popups

![Notifications and the volume ring over a window, break time, a snap zone, and the desktops gliding past](popups.jpg)

- **Notifications** slide in at the side like osu!'s, each in the next combo colour, with a line that runs down until they leave. Copying a file fills a ring. Buttons, answering in place and dragging a screenshot out of it work as in KDE's, and KDE keeps its list in the tray as before. *Do not disturb*, the corner you chose and what each app may show are still set in KDE's settings.
- **Volume, brightness and keys:** the keys show a ring at the left, over every window. The keyboard layout, the touchpad, Wi-Fi and the power profile show a small card.
- **Break time:** osu! gives you a break in a long song, and this does it for a long stretch of work. After an hour at the computer without a pause, the screen dims and a countdown of five minutes runs, with how long you have been here. Any key skips it. It waits while something is in full screen or *Do not disturb* is on. This is off until you switch it on under *Popups*, where you also set how often and how long.

*Popups* in the settings has a switch for each.

### From login to lock

![The login screen, the loading screen, the lock screen and the results when you leave](circle.jpg)

The circle is there from the first screen to the last, in your skin and with your background.

- **Loading:** the circle waits with a ring that fills, then becomes the clock on the desktop, and the panel drops in.
- **Lock screen:** every letter of your password is a hit circle in the next combo colour, and the combo counts up. The right password bursts them, a wrong one breaks the combo. KDE still checks the password, and *KDE's lock screen* in the corner goes back to KDE's own look for that time. If Plectrum's could not load, KDE shows its own.
- **Results when you leave:** log out, restart or shut down, from Plectrum or from KDE's menus, and you see your day first: the time you were here, songs, best combo, commands that worked, the apps you used most and a grade. Press the button to go or *Stay* to come back.
- **Login screen:** only with `--login-screen`, because it belongs to the whole computer and not to you alone. It needs SDDM. Before it is chosen, the installer tries it as SDDM would, and if SDDM cannot show it, your old one stays. Plasma's newer *Plasma Login Manager* takes no themes, so there it stays KDE's.

*Popups* in the settings turns the results and the lock screen off.

## More than one screen

The main screen keeps the circle and the menu. The other screens don't copy it: each one shows one thing. Right-click a screen to pick what.

![Four screens: the main menu, the song select, the leaderboard and the visualiser](screens.jpg)

| Screen | What it shows |
|---|---|
| **Song select** | The music list, always open: the song's background, who mapped it, its tempo and difficulty, and the next three songs Plectrum's player will play. Click a song to play it. |
| **Leaderboard** | The apps you used today, ranked by how long each was the one in front. Each gets a grade, as in osu! (SS for three hours, S for 90 minutes, then A, B, C and D), its share of the day and its combo (the days in a row you used it). Click one to open it. Your player card sits next to it, bigger. |
| **Visualiser** | The song's background and its name, with the music drawn in one of six styles (below). In kiai time the screen flashes on the beat. |
| **Results** | Your day as osu!'s results screen: a grade, your accuracy, best combo, 300s and misses from the terminal (see [Terminal](#terminal)), the time you spent at the desktop and the songs you played. |
| **Big clock** | The time and the date, large, in a ring that fills up over the hour. |
| **Now playing** | The song's picture, its name and tempo, where it is, and buttons to go back, pause and skip. |
| **Calm** | Only the triangles, or the skin's background. |

![The visualiser's six styles: bars, a ring round the song's picture, a waveform, a kiai fountain, mania lanes and judgements](visualiser.jpg)

Right-click a screen and pick *Customise this screen…* to change it without leaving the desktop. The same options are in *settings*, *Visualiser*, for every screen at once, next to the bars round the main screen's circle (on or off, their colours and their strength):

- **Style:** bars (as many as you like, as tall as you like, from the bottom or mirrored round the middle), a ring round the song's picture, a waveform, a kiai fountain of triangles, mania lanes (4K or 7K) with notes falling on the beat, or judgements: every beat scored 300, 100, 50 or miss, with a combo, accuracy and a grade. A beat as loud as the song's usual beats is a 300.
- **Colours:** the skin's combo colours, the accent colour, or colours taken from the song's picture.
- **Strength:** calm, normal or wild. **Background dim** and **background blur** behind it.
- **Skin on this screen:** a different skin for this screen alone. It brings its background and colours; windows, the pointer and the sounds keep the desktop's skin.
- **Move things on this screen:** drag the song's name, the player card, the clock and the other blocks where you want them. *Put back* undoes it.

![Results, the big clock, now playing, and the panel that customises a screen](roles.jpg)

- A screen you plug in later picks for itself: the second one gets the song select, the third the visualiser, the rest stay calm. Each gets a slim panel with its own windows and the clock.
- The triangles carry on from one screen to the next and move together, and only the outer edges of the whole desktop flash on the beat, not the edges where two screens meet.
- The menus open where the pointer is. Meta and Alt+Space open on that screen, and the other screens dim while a menu or the leave screen is up.
- Drag the song at the top right of the main screen onto another screen to show it there, big, with the visualiser. A button at the top right brings back what was there.

## Music from other apps

The music list shows more than your Music folder and the folders you add:

| Source | What you see | Playing it |
|---|---|---|
| **osu!** | The Songs folder of osu! (stable, under Wine, osu-winello or Lutris), with each song's title, artist, background, mapper, difficulties and timing | Plectrum plays it, from the preview point |
| **Elisa, Strawberry, Clementine, Rhythmbox, Lollypop** | The folders their collections come from | Plectrum plays it |
| **Spotify** | The playlists, albums and artists in Spotify's *recently played*, and every song you play in it from now on, with covers | Spotify plays it (and starts if it is closed) |
| **Browsers and other players** | What they played, if it has an address: a YouTube video, a file | Opens the page in your browser, or plays the file |

Plectrum remembers what other apps played in `~/.local/state/plectrum/heard.json`, on this computer only. To get the names of Spotify playlists it asks Spotify's public page for them, sending nothing but their ids. Songs downloaded in Spotify stay locked inside Spotify, so they play there. `other_apps = no` in `band.conf` turns all of this off.

## Skins

Plectrum uses real osu! skins: the same `.osk` files and skin folders that osu! and osu!lazer use, whether you made them, downloaded them or already have them in osu!. Pick one and the whole desktop changes with it: the background, the clock circle and its numbers, the menu colours, the pointer, the panels and the sounds.

![The desktop in its built-in look and in three osu! skins](skins.jpg)

*Tidepool, Ember and Neon Grid are ordinary osu! skins made for this picture, because skins from the community belong to their artists. A skin you download changes the desktop the same way.*

You can pick one in three places:

- **KDE's settings:** right-click the desktop, *Configure Plectrum Stage*, *osu! skin*.
- **The desktop's own settings:** *settings* in the menu, *Skin*.
- **Files:** double-click an `.osk` file, drop it on the desktop, or run `plectrum skin ~/Downloads/MySkin.osk`.

![The settings, one long page with an icon for each section down the left: the skins, and further down the visualiser for the main circle and for screen 2](settings.jpg)

The settings are one long page, as in osu!lazer: scroll through it, or click an icon down the left to glide to that section (point at the icons to see their names). The icon of the section you are in lights up.

Getting new skins, under *Skin*:

- **File** adds an `.osk` from your disk. **Link** takes the address of an `.osk` (the link of a download button) and downloads it. **Browse** opens osu!'s skinning forum or the osu! wiki in your browser.
- **New skins find you:** when an `.osk` lands in your Downloads folder, or osu!lazer exports one, a notification asks *Wear it* or *Try it on*. Turn this off under *Desktop*, *Offer new skins*.
- **Try on:** point at a skin and press *try on* to wear it for 30 seconds. Press *Keep* if you like it; otherwise your skin comes back by itself.
- **Favourites:** the heart next to a skin. The heart above the list shows only your favourites, and with more than eight skins a search box appears.

Skins that osu! already has on this computer (Wine, osu-winello or Lutris) are listed by themselves. To add other folders, put `skins = /path/one; /path/two` in `band.conf`. osu!lazer keeps its skins in a database: in lazer, *Settings*, *Skin*, *Export* gives an `.osk`, and Plectrum offers it to you.

### Mix skins

*Mix* takes each part from any skin you have: the menu colours, the background, the clock circle, the clock numbers, the pointer, its trail, the hit bursts and grades, the song list, the leave screen, the sounds and the mod icons. A part you pick from another skin is pinned: it stays when you change skin. *Unpin all* goes back to wearing one skin.

- **Loadouts** save the skin you wear with your mix and your sounds under a name, and *Wear* puts it all back on in one go.
- **Save as .osk** (or *.osk* next to a loadout) writes your mix as an ordinary osu! skin in your Downloads folder, to use in osu! or to share. It holds only pictures and sounds from the skins you mixed, so the same rules apply to sharing it as to sharing those skins.

### Sounds and the pointer

- **Sound:** for every event (pointing at things, choosing, going back, a window opening, logging in and the rest) pick the skin's sound, Plectrum's own, silence, or any sound in the skin. The play button plays it.
- **Pointer:** its size, whether the skin's pointer turns, and the skin's middle dot. On the desktop the pointer leaves a trail (the skin's own, smoke, the skin's `cursor-smoke` if it has one, a comet, the combo colours, or none, as long or short as you like), and a click shows a ring, the skin's 300, its lighting, or nothing.
- **Desktop:** an accent colour of your own instead of the skin's, and the panel as *slim*, *floating* or a taller *toolbar*.

What a skin changes:

| From the skin | On the desktop |
|---|---|
| `menu-background` | The desktop background (otherwise triangles in the skin's colours) |
| Combo colours | The accent colour, the menu buttons, the window frames, the panel and the terminal |
| `hitcircle`, `hitcircleoverlay`, `approachcircle`, number font | The clock circle and its digits. Small pictures are redrawn large with clean edges, so the clock is sharp on a big screen too |
| `cursor`, `cursortrail`, `cursor-smoke` | The mouse pointer everywhere, and its trail on the desktop |
| `menu-button-background`, `menu-back`, `selection-*` | The panels and buttons in the launcher and the music list. osu! paints the song panels pink and blue; here they take the skin's own colours |
| `pause-*` | The leave screen. The skin's buttons sit where osu! puts them, so they line up with its pause picture, with a label under each saying what it does here |
| Menu, click and hit sounds | The desktop's sounds. If the skin's clicks are silent files, rows in the launcher and the music list still click, with Plectrum's own sound |
| `welcome`, `seeya` | The voice when you log in and leave |

`plectrum skin random` picks one for you, and `plectrum skin default` goes back to the built-in look. `plectrum skins` lists what you have. Plectrum ships no osu! artwork, so the built-in look is its own.

## Mods

osu!'s mods, for the desktop, under *Mods* in the settings. Wear as many as you like; their badges sit at the top of the main screen. Easy and Hard Rock, and Nightcore and Daycore, cannot go together.

| Mod | On the desktop |
|---|---|
| **EZ** Easy | Bigger text and pointer, slower animations |
| **HR** Hard Rock | More contrast in the colours, and no see-through windows |
| **HD** Hidden | The panels hide until you touch the screen's edge |
| **FL** Flashlight | Every window but the one you are using dims |
| **DT** Double Time | Animations run twice as fast |
| **NC** Nightcore | Plectrum's player plays 1.5× as fast, and higher |
| **DC** Daycore | Plectrum's player plays at 0.75×, and lower |
| **RX** Relax | No desktop sounds, and calmer motion on the desktop |
| **AP** Autopilot | A new skin by itself: every login, every day (from your favourites if you like), or one skin by day and another by night |

- Flashlight dims whole windows; it does not follow the pointer with a circle as osu!'s does.
- Nightcore and Daycore change only Plectrum's own player. Spotify, browsers and other players play as they always do.
- Taking a mod off puts back exactly what it changed.

## Terminal

![kitty with the Plectrum prompt](terminal.jpg)

Konsole and kitty take the colours of your skin, and zsh gets a prompt to match. They change when you change skin, in windows that are already open too.

- **kitty:** see-through, tinted with the skin's colours. Ctrl+Shift+A then M or L makes that window more or less solid. To keep a level, put `background_opacity 0.5` (0 is clear, 1 is solid) at the end of your `kitty.conf`, and `background_blur 32` if you like frosted glass. A beam cursor with a trail, and slanted tabs in the accent colour. Your `kitty.conf` stays yours: Plectrum adds one `include` line at the end, so anything you set after it wins.
- **zsh:** the first line shows where you are on slanted bars in the menu's colours, with the git branch, the Python venv and the host over ssh. The second is a hit circle in the next combo colour.
- **Combo:** each command that works is a hit, and the right side shows `300` and your combo. One that fails is a red ✗ and `miss` with the exit code, and the combo breaks. Ctrl+C and Ctrl+Z don't count. A combo of 10 or more snaps when it breaks, and every 50 gets a sound.
- Commands that take 2 seconds or longer show how long they took.

Plectrum adds one line to your `.zshrc`. Without `--terminal` it does this only if zsh is already your shell or you have a `.zshrc`, and it never changes your shell. If it makes a `.zshrc` for you, it also sets up history, keys, completion and a few aliases. After `--terminal`, log out and back in for zsh to become your shell.

| Setting | Effect |
|---|---|
| `PLECTRUM_PROMPT=0` | Keep your own prompt and take only the colours. Set it before the Plectrum line. |
| `PLECTRUM_SLANTS=1` | Slanted bars outside kitty. Your font needs the powerline glyphs. |
| `shell_sounds = no` | In `band.conf`: no sounds from the prompt |

zsh-syntax-highlighting and zsh-autosuggestions get the skin's colours too, if they are installed.

## Change things

- **Desktop:** *settings* in the menu is one long page with eleven sections: *Skin*, *Mix*, *Visualiser*, *Pointer*, *Mods*, *Music*, *Sound*, *Taskbar*, *Windows*, *Popups* and *Desktop* (see [Skins](#skins), [The taskbar](#the-taskbar), [Windows](#windows), [Popups](#popups), [More than one screen](#more-than-one-screen) and [Mods](#mods)). Right-click the desktop, *Configure Plectrum Stage*, *Stage* for your own wallpaper, the pointer trail and a 12-hour clock. Right-click another screen for what it shows (see [More than one screen](#more-than-one-screen)).
- **Music folders:** under *Music* in the settings, type a folder, like `/mnt/music`, and press *Add*, or pick one with *Choose…*. Its songs, and those in the folders inside it, join the music list without a restart (30,000 songs at most, all folders together). The bin takes a folder off the list and leaves the files alone.
- **Updates:** Plectrum looks at login whether GitHub's `main` has something newer. If so, the settings open with a list of what changed and an *Update* button, which runs the installer in a terminal window, because a new package can need your password. An update that is cut short, by a closed window or a logout, finishes at the next login. *Desktop*, *Updates* in the settings shows the version you have, looks again when you ask, and turns the look at login off.
- **osu!lazer:** `plectrum osu` installs it or brings it up to date (see [Install](#install)).
- **Sounds:** `plectrum mute`, `plectrum unmute`, `plectrum volume 40` (if your shell cannot find `plectrum`, it is in `~/.local/bin`)
- **The rest** goes in `~/.config/plectrum/band.conf`. Run `systemctl --user restart plectrum-band` afterwards.

```ini
[band]
window_sounds = yes     # opening, closing, minimising
volume_scale = yes      # the volume keys climb a scale
welcome = yes           # a sound when you log in
skin_cursor = yes       # no keeps Plectrum's own pointer whatever the skin
skins = ~/osu/Skins     # more folders with skins, separated by ;
autoplay = first        # first, always or never
music = /mnt/music      # extra folders, separated by ; (Music in the settings changes this too)
music_volume = 80       # Plectrum's own player; the music meter changes it too
tap_sounds = yes        # with --taps: no keeps only the counter
shell_sounds = yes      # the zsh prompt's combo sounds
other_apps = yes        # osu!, Spotify and other apps' music in the music list
accent = 66ccff         # your own accent colour, without the # (band.conf reads # as a comment)
cursor_size = 0         # 24, 32, 48, 64 or 96; 0 leaves KDE's size
cursor_spin = skin      # skin, spin or still
cursor_middle = yes     # the skin's cursormiddle on top of its pointer
trail = skin            # on the desktop: skin, smoke, puffs, comet, combo or off
trail_length = 5        # 1 to 10
clicks = ring           # ring, hit, light or off
mods = HD, FL           # any of EZ HR HD FL DT NC DC RX AP
autopilot = daily       # login, daily or daynight
day_skin =              # with daynight: pick both under Mods in the settings
night_skin =
favourites_only = no    # Autopilot picks only from your favourites
panel = slim            # slim, floating or toolbar
vis_circle = yes        # the bars round the main screen's circle
vis_colours = combo     # combo, accent or picture
vis_strength = normal   # calm, normal or wild
task_style = circles    # the taskbar: circles, slider, plates or icons
task_size = normal      # small, normal or large
task_titles = auto      # off, active (only the window in front), all, or auto: only with plates
task_colours = combo    # combo, accent or app
task_align = start      # start or centre
task_preview = pictures # when you point at an app: pictures, names or off
task_middle = new       # middle click: new (another window), close or off
task_wheel = yes        # the wheel goes from window to window
task_peek = yes         # pointing at a picture shows only that window
task_beat = yes         # the window in front moves with the music
task_numbers = no       # show the numbers for Meta+1 to Meta+9
task_group = yes        # an app's windows under one icon
task_desktop = yes      # only the windows of the virtual desktop you are on
fly = yes               # windows fly into their hit circle
grow = yes              # menus and popups grow from what you clicked
glide = yes             # virtual desktops slide past
wave = yes              # a new skin comes as a wave
snap_zone = yes         # the zone at the screen's edges, from your next login
switcher = yes          # Alt+Tab as a song select
overview = yes          # Meta+W: every window as a beatmap card
app_style = no          # KDE's apps with osu!lazer's buttons (Plasma 6.7 or newer)
toasts = yes            # notifications like osu!'s
osd = yes               # rings for the volume, brightness and other keys
break_time = no         # yes reminds you to take a break
break_after = 60        # minutes at the computer: 30, 45, 60, 90 or 120
break_length = 5        # minutes: 1, 3, 5 or 10
results = yes           # your day when you leave
lock = yes              # the lock screen with the circle, from your next login
watch_downloads = yes   # offer skins that land in Downloads or come from osu!lazer
update_check = yes      # look at login for a newer Plectrum
```

The settings in the menu write these for you. Which part comes from which skin, your loadouts, favourites and sound picks are kept in `~/.config/plectrum/skins.json`.

## Good to know

- The visualiser and the beat-driven motion follow whatever is playing. Finding the beat takes a few seconds, and music without a steady pulse confuses it.
- Desktop icons are hidden. The files are still in `~/Desktop`.
- Windows wobble with KDE's own *Wobbly Windows* effect, set a little springier than KDE's default. Turn it off in System Settings, under *Desktop Effects*. *Undo* puts back what you had.
- Days and months are in English, like the rest of Plectrum. The time format and the first day of the week come from your system.
- The built-in track plays once, the first time you log in.
- KDE checks your password on the lock screen, and SDDM on the login screen. Plectrum only draws them and never keeps what you type.
- A login screen runs before anybody is logged in and cannot read your home folder. So with `--login-screen`, Plectrum keeps a copy of your skin's colours, its circle and its background in `/var/lib/plectrum/login`, where every user of this computer could look at it. The theme itself belongs to root, and only that one folder is yours to write to. `plectrum uninstall` removes both and brings back the theme you had. You can also pick another one in System Settings, under *Login Screen (SDDM)*, and updates then leave it alone.
- On Bazzite, Kinoite and Aurora the folder for login screens cannot be written, so `--login-screen` tells you and leaves yours alone.
- KDE's apps get osu!lazer's buttons through Union, KDE's new style engine. It is young: in some apps a box that is only partly ticked looks empty. On Plasma 6.7, desktops in a language written from right to left keep KDE's Breeze buttons.
- So that a screen you plug in later gets the stage too, Plasma is told the global theme is *Plectrum*. Only the name is set, nothing of the theme is applied, and *Undo* puts the old name back.
- It stops drawing behind a maximised window (and carries on while *Show desktop* has the window out of the way) and lets the sound card sleep when nothing plays.
- While the volume meters are on screen, KDE's own volume popup is switched off, so the number does not show twice. It comes back a moment after you stop scrolling. With *Volume, brightness and keys* on, KDE's stays off for as long as Plectrum's desktop is there to show the ring.
- The *music* meter changes the volume of the player that is playing, if it lets other apps do that (Plectrum's own player, Spotify and most others do). Otherwise it shows a dash.
- The player card's numbers are kept in `~/.local/state/plectrum/stats.json`, on this computer only. Delete the file to start again at level 1. The time counts only while the screen is unlocked.
- The leaderboard learns which app is in front from KWin: only the app's name (its `.desktop` file), never a window title. The seconds per app and day are kept in `~/.local/state/plectrum/apps.json`, on this computer only, for 60 days. Delete the file to start again. Nothing counts while the screen is locked.
- Songs from a beatmap start at the preview point only when you pick them in the music list. When one song follows another, it plays from the start.
- The tray icons are an icon theme called *Plectrum*. It has only those icons and takes everything else from the icon theme you had before.
- Updating from an older Plectrum swaps the panel's clock and KDE's taskbar for Plectrum's own, with the same pinned apps, and adds the search button, once. Put KDE's taskbar back by hand and it stays. `--keep-panel` leaves the panel alone. Updating also puts the stage on screens that had the normal desktop, once.
- Offering new skins means looking at the names of new `.osk` files in your Downloads folder and osu!lazer's exports folder. Nothing else in those folders is read, and nothing leaves the computer.
- Looking for an update asks GitHub for the newest commit and, if there is one, what changed since yours. It is a plain request that says nothing about you. `update_check = no` stops the look at login, and opening the settings then asks nothing either.
- *Link* downloads only the address you give it, with a plain request that says nothing about you, and keeps the file only if it is an osu! skin.
- The *Results* screen and the terminal's combo count only in zsh with Plectrum's prompt. The numbers stay in `~/.local/state/plectrum/stats.json`.
- `--taps` installs a locked-down system service. It tells your session that a key was pressed and whether it was space, Enter or Backspace, never which letter. It is silent on the lock screen, and nothing is stored.

## Undo

Save any mixes you want to keep with *Save as .osk* before removing Plectrum. Uninstall deletes imported skins, settings and local statistics.

```sh
plectrum uninstall
```

Log out and back in to finish. Plectrum restores its saved desktop and panel layout, KDE settings and previous shell where applicable. It removes its lines from `kitty.conf` and `.zshrc`. Installed packages and osu!lazer stay. If you installed with `--login-screen`, it asks for `sudo` to put your former login screen back. On NixOS, remove any Plectrum options you added to your system configuration and rebuild.

## Licence

MIT, including the artwork, the sounds and the song. The window effect in `kwin/effects` is GPL-2.0-or-later. The fonts are Quicksand and Fredoka, under the SIL Open Font License (see `fonts/`). The icons come from Font Awesome Free 6.5.2 by Fonticons, Inc., under CC BY 4.0. The two voice lines in `band/voice` were spoken by [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open text-to-speech model (Apache 2.0).

Plectrum is not made by or connected with ppy or osu!. Skins belong to the people who made them.

To see how the built-in theme works, start with the generators. [`tools/make_song.py`](../tools/make_song.py) renders the song, and [`tools/build_theme.py`](../tools/build_theme.py) makes the built-in pointer, system sounds and Plasma style. [`band/skin.py`](../band/skin.py) and [`band/theme.py`](../band/theme.py) turn a skin into colours, window frames and a pointer.
