# Plectrum

A KDE Plasma desktop that looks and feels like osu!'s main menu. The clock sits in a big beating circle with a visualiser around it. Click the circle and the menu slides out. Apps open from a song-select wheel, and the desktop plays sounds as you use it. Drop in a real osu! skin and the whole desktop changes with it: colours, window frames, pointer, background, the circle and its numbers, buttons and sounds.

![The desktop](docs/home.jpg)

Got osu! skins? Use them here: see [Skins](#skins).

## Install

Works on **CachyOS/Arch**, **Fedora** (also the image-based ones: Bazzite, Kinoite, Aurora), **Debian 13** and **NixOS** (see [NixOS](#nixos)), with KDE Plasma 6.3 or newer.

```sh
curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh
```

Options go after `sh -s --`, for example `curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh -s -- --terminal --skin ~/Downloads/MySkin.osk`. The [one-line script](site/install.sh) only downloads the newest Plectrum from GitHub and runs its `install.sh`. You can also do that yourself:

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

osu!lazer then updates itself whenever it starts. `plectrum osu` does the same check any time. A missing network never stops the install: it says so and goes on.

To update, run the same line again (or `git pull` and `./install.sh` in your clone).

| Option | |
|---|---|
| `--skin FILE` | Start with this osu! skin (`.osk`, `.zip` or a skin folder) |
| `--taps` | A hit sound for every key you press, and a combo counter |
| `--terminal` | Also install kitty and zsh, make zsh your shell and kitty KDE's terminal (see [Terminal](#terminal)) |
| `--keep-panel` | Leave your panels alone, and give other screens no panel of their own |
| `--reset-layout` | Set up the panel and desktop again. A normal re-run updates Plectrum and leaves your layout as it is. |
| `--no-osu` | Don't install or update osu!lazer |

### NixOS

Turn on Plasma 6 in `configuration.nix` (`services.desktopManager.plasma6.enable = true;`), then use the same line as everywhere else. NixOS has no packages to install, so instead the script builds what Plectrum needs (Python with its libraries, mpv and a few small tools) with Nix, from your system's nixpkgs, into `~/.local/share/plectrum/env`. On a system with flakes and no channels, it takes nixpkgs from the flake registry. It needs no `sudo` and adds nothing to your system or your profile. Running the line again updates that too, and after `plectrum uninstall` the next garbage collection frees the space.

Two options and osu!lazer touch the system, and on NixOS those belong in `configuration.nix`:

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
- `--terminal`: kitty, zsh and your login shell come from `configuration.nix`. The script tells you what to add if they are missing:

  ```nix
  environment.systemPackages = with pkgs; [ kitty zsh-syntax-highlighting zsh-autosuggestions ];
  programs.zsh.enable = true;
  users.users.you.shell = pkgs.zsh;
  ```

## Use it

![The menu with the player card, an osu! song in the music list, apps, leaving, settings, the panel player, the volume meters, and kiai time on an osu! song's background](docs/tour.jpg)

| | |
|---|---|
| **The circle** | Click it to open the menu. Drag it and it springs back. While music plays, bars in the skin's colours dance around it, it gives a little on every beat, triangles fly off, and the edges of the screen flash once a bar. |
| **Player card** | Top left, as in osu!'s menu: your picture and name, the time you have spent at this desktop, the songs you played and a level that grows with that time (level 2 after half an hour, 3 after two hours, 5 after eight). Under it: how many songs you have, and how long Plasma has been running. Click it to change your picture and name. |
| **Menu** | apps, files, web, music, leave and settings. The keys 1–6 pick them too. |
| **Meta key** | The app launcher. Type to search, use the arrows or the mouse, and press Enter. Tab switches category, F2 picks something at random, and right-click shows what you can do with an app: its own actions and recent files, Pin to Task Manager and Edit Application…. Drag the scroll bar at the right edge to move through a long list. A row under the pointer slides out, lights up and clicks, like a song in osu!. |
| **Music** | Your songs as a list, with their covers and tabs for where they come from (see [Music from other apps](#music-from-other-apps)). Click a song to play it. Tab switches source, F2 picks one at random. A scroll bar at the right edge shows where you are in a long list: drag it, or click along it to jump there. A song from an osu! beatmap shows what osu!'s song select shows: its background behind the list (and on the desktop while it plays), who mapped it, its tempo, its hardest difficulty and that difficulty's circle size, HP drain, accuracy and approach rate. It starts playing at the beatmap's preview point. |
| **osu! songs on the desktop** | A song from a beatmap beats to the map's own timing, not a guess. In its kiai time the circle flashes on every beat, throws triangles, the triangles behind it speed up, and the screen's edges flash left and right in turn. |
| **Leave** | Restart and Shut down only happen if you hold the button. Lock, sleep and log out are below them. However you leave, even from KDE's own menus, a voice says "see you next time!", and it says "welcome back!" when you log in. |
| **Now playing** | The song at the top right. Point at it and buttons drop down: previous, play or pause, next and the music list. Click the line under the title to jump in the song. |
| **Volume** | Scroll anywhere on the desktop and osu!'s volume meters come in from the left. Scroll over *music* or *effects* to change those instead of the speakers, and click the big one to mute. |
| **Panel player** | Click to open, middle-click to pause, scroll to change song. When more than one app has a song loaded, pick which one it controls at the top. |
| **Search** | Alt+Space, or the magnifier in the panel, drops a search bar from the top of the screen. It finds apps, files, settings and sums (type `=12*7`). Enter opens the top result, the arrows pick another, Esc closes it. KDE's own search keeps Alt+F2. |
| **Clock** | The panel clock has a small clock face and shows how long you have been here. Click it for the time with seconds and a calendar: today is a hit circle, the arrows or the mouse wheel change month, and clicking the month's name comes back to today. |
| **Panel** | Dark like osu!'s toolbar. An app lights up when you point at it, and the one in front has a line in the accent colour under it. Volume, network, battery, brightness, notifications and the other tray icons are drawn in the same style and take the skin's colours. |
| **Windows** | They spring up when they open and drop away when they close. Grab one by its title bar and it lifts a little and wobbles as you swing it, then settles back with a small bounce when you let go. Resizing stays steady. |
| **Files** | Meta+E opens Dolphin, and folders from other apps open in it too. It takes the skin's colours and plays the window sounds. |
| **Keyboard on the desktop** | Space plays or pauses, Enter opens the menu, Esc goes back. Z, X, C, V and B are previous, play (from the start if it is already playing), pause, stop and next, as in osu!'s menu. |

It follows any player: Spotify, browsers, anything with media controls. With nothing else running it plays your Music folder, and it fades out and pauses as soon as another app starts playing.

![The search bar and the panel clock's calendar](docs/panel.jpg)

![A window bending as it is dragged across the desktop](docs/wobble.jpg)

## More than one screen

The main screen keeps the circle and the menu. The other screens don't copy it: each one shows one thing. Right-click a screen to pick what.

![Four screens: the main menu, the song select, the leaderboard and the visualiser](docs/screens.jpg)

| | |
|---|---|
| **Song select** | The music list, always open: the song's background, who mapped it, its tempo and difficulty, and the next three songs Plectrum's player will play. Click a song to play it. |
| **Leaderboard** | The apps you used today, ranked by how long each was the one in front. Each gets a grade, as in osu! (SS for three hours, S for 90 minutes, then A, B, C and D), its share of the day and its combo (the days in a row you used it). Click one to open it. Your player card sits next to it, bigger. |
| **Visualiser** | The song's background, its name, and the bars in a row along the bottom. In kiai time the screen flashes on the beat. |
| **Calm** | Only the triangles, or the skin's background. |

- A screen you plug in later picks for itself: the second one gets the song select, the third the visualiser, the rest stay calm. Each gets a slim panel with its own windows and the clock.
- The triangles carry on from one screen to the next and move together, and only the outer edges of the whole desktop flash on the beat, not the edges where two screens meet.
- The menus open where the pointer is. Meta and Alt+Space open on that screen, and the other screens dim while a menu or the leave screen is up.
- Drag the song at the top right of the main screen onto another screen to show it there, big, with the visualiser. A button at the top right brings back what was there.

## Music from other apps

The music list shows more than your Music folder:

| Source | What you see | Playing it |
|---|---|---|
| **osu!** | The Songs folder of osu! (stable, under Wine, osu-winello or Lutris), with each song's title, artist, background, mapper, difficulties and timing | Plectrum plays it, from the preview point |
| **Elisa, Strawberry, Clementine, Rhythmbox, Lollypop** | The folders their collections come from | Plectrum plays it |
| **Spotify** | The playlists, albums and artists in Spotify's *recently played*, and every song you play in it from now on, with covers | Spotify plays it (and starts if it is closed) |
| **Browsers and other players** | What they played, if it has an address: a YouTube video, a file | Opens the page in your browser, or plays the file |

Plectrum remembers what other apps played in `~/.local/state/plectrum/heard.json`, on this computer only. To get the names of Spotify playlists it asks Spotify's public page for them, sending nothing but their ids. Songs downloaded in Spotify stay locked inside Spotify, so they play there. `other_apps = no` in `band.conf` turns all of this off.

## Skins

Plectrum uses real osu! skins: the same `.osk` files and skin folders that osu! and osu!lazer use, whether you made them, downloaded them or already have them in osu!. Pick one and the whole desktop changes with it: the background, the clock circle and its numbers, the menu colours, the pointer, the panels and the sounds.

![The desktop in its built-in look and in three osu! skins](docs/skins.jpg)

*Tidepool, Ember and Neon Grid are ordinary osu! skins made for this picture, because skins from the community belong to their artists. A skin you download changes the desktop the same way.*

You can pick one in three places:

- **KDE's settings:** right-click the desktop, *Configure Plectrum Stage*, *osu! skin*.
- **The desktop's own settings:** the gear in the menu.
- **Files:** double-click an `.osk` file, drop it on the desktop, or run `plectrum skin ~/Downloads/MySkin.osk`.

Skins that osu! already has on this computer (Wine, osu-winello or Lutris) are listed by themselves. To add other folders, put `skins = /path/one; /path/two` in `band.conf`. osu!lazer keeps its skins in a database: export one from lazer's settings to get an `.osk`.

What a skin changes:

| From the skin | On the desktop |
|---|---|
| `menu-background` | The desktop background (otherwise triangles in the skin's colours) |
| Combo colours | The accent colour, the menu buttons, the window frames, the panel and the terminal |
| `hitcircle`, `hitcircleoverlay`, `approachcircle`, number font | The clock circle and its digits |
| `cursor`, `cursortrail` | The mouse pointer everywhere, and its trail on the desktop |
| `menu-button-background`, `menu-back`, `selection-*` | The panels and buttons in the launcher and the music list. osu! paints the song panels pink and blue; here they take the skin's own colours |
| `pause-*` | The leave screen. The skin's buttons sit where osu! puts them, so they line up with its pause picture, with a label under each saying what it does here |
| Menu, click and hit sounds | The desktop's sounds. If the skin's clicks are silent files, rows in the launcher and the music list still click, with Plectrum's own sound |
| `welcome`, `seeya` | The voice when you log in and leave |

`plectrum skin random` picks one for you, and `plectrum skin default` goes back to the built-in look. `plectrum skins` lists what you have. Plectrum ships no osu! artwork, so the built-in look is its own.

## Terminal

![kitty with the Plectrum prompt](docs/terminal.jpg)

Konsole and kitty take the colours of your skin, and zsh gets a prompt to match. They change when you change skin, in windows that are already open too.

- **kitty:** see-through, tinted with the skin's colours. Ctrl+Shift+A then M or L makes that window more or less solid. To keep a level, put `background_opacity 0.5` (0 is clear, 1 is solid) at the end of your `kitty.conf`, and `background_blur 32` if you like frosted glass. A beam cursor with a trail, and slanted tabs in the accent colour. Your `kitty.conf` stays yours: Plectrum adds one `include` line at the end, so anything you set after it wins.
- **zsh:** the first line shows where you are on slanted bars in the menu's colours, with the git branch, the Python venv and the host over ssh. The second is a hit circle in the next combo colour.
- **Combo:** each command that works is a hit, and the right side shows `300` and your combo. One that fails is a red ✗ and `miss` with the exit code, and the combo breaks. Ctrl+C and Ctrl+Z don't count. A combo of 10 or more snaps when it breaks, and every 50 gets a sound.
- Commands that take 2 seconds or longer show how long they took.

Plectrum adds one line to your `.zshrc`. Without `--terminal` it does this only if zsh is already your shell or you have a `.zshrc`, and it never changes your shell. If it makes a `.zshrc` for you, it also sets up history, keys, completion and a few aliases. After `--terminal`, log out and back in for zsh to become your shell.

| | |
|---|---|
| `PLECTRUM_PROMPT=0` | Keep your own prompt and take only the colours. Set it before the Plectrum line. |
| `PLECTRUM_SLANTS=1` | Slanted bars outside kitty. Your font needs the powerline glyphs. |
| `shell_sounds = no` | In `band.conf`: no sounds from the prompt |

zsh-syntax-highlighting and zsh-autosuggestions get the skin's colours too, if they are installed.

## Change things

- **Desktop:** right-click it, *Configure Plectrum Stage*, *Stage*. You can show your own wallpaper, turn off the pointer trail or use a 12-hour clock. The settings in the menu do the same and set the sound volume.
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
music = /mnt/songs      # extra folders, separated by ;
music_volume = 80       # Plectrum's own player; the music meter changes it too
tap_sounds = yes        # with --taps: no keeps only the counter
shell_sounds = yes      # the zsh prompt's combo sounds
other_apps = yes        # osu!, Spotify and other apps' music in the music list
```

## Good to know

- The visualiser and the beat-driven motion follow whatever is playing. Finding the beat takes a few seconds, and music without a steady pulse confuses it.
- Desktop icons are hidden. The files are still in `~/Desktop`.
- Windows wobble with KDE's own *Wobbly Windows* effect, set a little springier than KDE's default. Turn it off in System Settings, under *Desktop Effects*. *Undo* puts back what you had.
- The built-in track plays once, the first time you log in.
- The login screen stays as it is, because changing it needs root. The lock screen gets the artwork.
- So that a screen you plug in later gets the stage too, Plasma is told the global theme is *Plectrum*. Only the name is set, nothing of the theme is applied, and *Undo* puts the old name back.
- It stops drawing behind a maximised window and lets the sound card sleep when nothing plays.
- While the volume meters are on screen, KDE's own volume popup is switched off, so the number does not show twice. It comes back a moment after you stop scrolling. The volume keys keep KDE's popup.
- The *music* meter changes the volume of the player that is playing, if it lets other apps do that (Plectrum's own player, Spotify and most others do). Otherwise it shows a dash.
- The player card's numbers are kept in `~/.local/state/plectrum/stats.json`, on this computer only. Delete the file to start again at level 1. The time counts only while the screen is unlocked.
- The leaderboard learns which app is in front from KWin: only the app's name (its `.desktop` file), never a window title. The seconds per app and day are kept in `~/.local/state/plectrum/apps.json`, on this computer only, for 60 days. Delete the file to start again. Nothing counts while the screen is locked.
- Songs from a beatmap start at the preview point only when you pick them in the music list. When one song follows another, it plays from the start.
- The tray icons are an icon theme called *Plectrum*. It has only those icons and takes everything else from the icon theme you had before.
- Updating from an older Plectrum swaps the panel's clock for the new one and adds the search button, once. `--keep-panel` leaves the panel alone. Updating also puts the stage on screens that had the normal desktop, once.
- `--taps` installs a locked-down system service. It tells your session that a key was pressed and whether it was space, Enter or Backspace, never which letter. It is silent on the lock screen, and nothing is stored.

## Undo

```sh
plectrum uninstall
```

This puts back every setting, your panel and your desktop, your icon theme, your file manager and Alt+Space, and deletes Plectrum's files and the skins you added. It takes its lines out of `kitty.conf` and `.zshrc` and gives you your old shell back. The packages and osu!lazer stay.

## Licence

MIT, including the artwork, the sounds and the song. The window effect in `kwin/effects` is GPL-2.0-or-later. The fonts are Quicksand and Fredoka, under the SIL Open Font License (see `fonts/`). The icons come from Font Awesome Free 6.5.2 by Fonticons, Inc., under CC BY 4.0. The two voice lines in `band/voice` were spoken by [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), an open text-to-speech model (Apache 2.0).

Plectrum is not made by or connected with ppy or osu!. Skins belong to the people who made them.

Everything here is made by code: `tools/make_song.py` renders the song, and `tools/build_theme.py` makes the built-in pointer, system sounds and Plasma style. `band/skin.py` and `band/theme.py` turn a skin into colours, window frames and a pointer.
