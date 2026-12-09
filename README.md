# Plectrum

A KDE Plasma desktop you can play. Six strings run across the screen and move to whatever music is on. Menus, windows and the volume keys are plucked in the key of the song.

![The desktop](docs/home.jpg)

See and hear it: [docs/demo.mp4](docs/demo.mp4), 44 seconds.

## Install

Works on **CachyOS/Arch**, **Fedora** and **Debian 13**, with KDE Plasma 6.3 or newer.

```sh
./install.sh                       # or pick a colour: --finish bubblegum
```

Then log out and back in once. The script asks for `sudo` to install a few packages (mpv and some libraries).

| Option | |
|---|---|
| `--finish NAME` | `sunburst` (default), `surf`, `midnight` or `bubblegum` |
| `--taps` | A soft click for every key you press, and a streak counter |
| `--keep-panel` | Leave your panels alone |
| `--reset-layout` | Set up the panel and desktop again. A normal re-run updates Plectrum and leaves your layout as it is. |

## Play

![Menu, songs, setlist and the other three finishes](docs/tour.jpg)

| | |
|---|---|
| **Desktop** | Click anywhere for the menu. Move across the strings to pluck them. |
| **Strum** | Hold and drag across the strings. On the beat it says "in the pocket" and counts. |
| **Record** | Click it to play or pause. Drag the pick along the strings to seek. |
| **Meta key** | The setlist: type, use the arrows or the mouse, press Enter. Tab switches category. |
| **Leave** | Log out, Restart and Shut down only happen if you hold the button. |
| **Panel player** | Click to open, middle-click to pause, scroll to change song. |
| **Keyboard on the desktop** | Space plays, Enter opens the menu, 1–6 pick from it, Esc goes back. |

It follows any player: Spotify, browsers, anything with media controls. With nothing else running it plays your Music folder.

## Change things

- **Colours:** `plectrum finish surf` (if your shell cannot find it, the full path is `~/.local/bin/plectrum`)
- **Desktop:** right-click it, *Configure Plectrum Stage*, *Stage*. You can show your own wallpaper, stop the hover sounds or use a 12-hour clock.
- **Sounds:** `plectrum mute`, `plectrum unmute`, `plectrum volume 40`
- **The rest** goes in `~/.config/plectrum/band.conf`. Run `systemctl --user restart plectrum-band` afterwards.

```ini
[band]
window_sounds = yes     # opening, closing, minimising
volume_scale = yes      # the volume keys climb a scale
welcome = yes           # a strum when you log in
autoplay = first        # first, always or never
music = /mnt/songs      # extra folders, separated by ;
music_volume = 80
tap_sounds = yes        # with --taps: no keeps only the counter
```

## Good to know

- It needs a few seconds to find the beat and gets about seven songs in eight right. Waltzes and music without a steady pulse confuse it.
- Desktop icons are hidden. The files are still in `~/Desktop`.
- The house track plays once, the first time you log in.
- Wobbly windows are switched on. Turn them off in System Settings, under *Desktop Effects*.
- The login screen stays as it is, because changing it needs root. The lock screen gets the artwork.
- A monitor you add later starts with the normal desktop. Right-click it, *Configure Desktop and Wallpaper*, and set *Layout* to *Plectrum Stage*.
- It stops drawing behind a maximised window and lets the sound card sleep when nothing plays.
- `--taps` installs a locked-down system service. It tells your session that a key was pressed and whether it was space, Enter or Backspace, never which letter. It is silent on the lock screen, and nothing is stored.

## Undo

```sh
plectrum uninstall
```

This puts back every setting, your panel and your desktop, and deletes Plectrum's files. The packages stay.

## Licence

MIT, including the artwork, the sounds and the song. The window effect in `kwin/effects` is GPL-2.0-or-later. The fonts are Monoton, Righteous and Outfit, under the SIL Open Font License (see `fonts/`).

Everything here is made by code: `tools/make_song.py` renders the song, `tools/build_theme.py` the colours, frames, pointers and system sounds.
