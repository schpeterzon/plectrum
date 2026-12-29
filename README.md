<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/hero.avif">
  <img src="docs/previews/hero.webp" width="100%" alt="Plectrum opens from a pulsing clock into the desktop menu and song select">
</picture>

<h1 align="center">Plectrum</h1>

<p align="center">
  <strong>The osu! main menu for KDE Plasma.</strong><br>
  Launch apps from song select. Watch the clock keep the beat. Wear your favourite skin.
</p>

<p align="center"><a href="#install"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-install.svg"><img src="docs/previews/ui/nav-install.svg" width="15%" alt="Install"></picture></a><a href="#menu"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-start.svg"><img src="docs/previews/ui/nav-start.svg" width="18%" alt="Tour the menu"></picture></a><a href="#skins"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-skins.svg"><img src="docs/previews/ui/nav-skins.svg" width="13.4%" alt="Skins"></picture></a><a href="#mods"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-mods.svg"><img src="docs/previews/ui/nav-mods.svg" width="13.4%" alt="Mods"></picture></a><a href="#screens"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-screens.svg"><img src="docs/previews/ui/nav-screens.svg" width="13.4%" alt="Screens"></picture></a><a href="#music"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-music.svg"><img src="docs/previews/ui/nav-music.svg" width="13.4%" alt="Music"></picture></a><a href="#undo"><picture><source media="(max-width: 600px)" srcset="docs/previews/ui/nav-m-leave.svg"><img src="docs/previews/ui/nav-leave.svg" width="13.4%" alt="Undo installation"></picture></a></p>

<a name="nixos"></a>

## <img src="docs/previews/ui/hit-install.svg" width="44" align="absmiddle" alt="">Install

**KDE Plasma 6.3+** on CachyOS, Arch, Fedora, Bazzite, Kinoite, Aurora, Debian 13 or [NixOS](docs/guide.md#nixos).

By default, Plectrum changes your desktop layout and panel, hides desktop icons and installs or updates **osu!lazer** (separate on NixOS). Files stay in `~/Desktop`.

Run as your usual user, then **log out and back in**. To keep your panel or skip osu!lazer, see the options below.

```sh
curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh
```

<details>
<summary><strong>Keep my panel, skip osu!lazer or start with a skin</strong></summary>

```sh
curl -fsSL https://osu.kismagyarorszag.com/install.sh | sh -s -- --keep-panel --no-osu
```

Mix and match the flags after `sh -s --`.

| Flag | Effect |
| --- | --- |
| `--keep-panel` | Keep your existing panels. |
| `--no-osu` | Skip installing or updating osu!lazer. |
| `--skin ~/Downloads/MySkin.osk` | Start with a skin file, archive or folder. |
| `--terminal` | Set up kitty as KDE’s terminal and zsh as your login shell. |
| `--taps` | Install a system service for typing sounds and a combo counter. [What it sees](docs/guide.md#good-to-know) |
| `--reset-layout` | Reapply the layout on update. |

The installer may ask for `sudo` to install packages. On image-based Fedora systems, reboot and run it again if prompted. On [NixOS](docs/guide.md#nixos), configure osu!lazer, the typing service and your shell separately.

</details>

The settings show an **Update** button when there is a newer version. Running the same command again also updates. [Read the installer](site/install.sh) · [Install from source](docs/guide.md#install) · [Undo](#undo)

<a name="use-it"></a>

## <img src="docs/previews/ui/hit-menu.svg" width="44" align="absmiddle" alt="">Menu

**Click the clock.** It slides aside to reveal apps, files, web, music, leave and settings. Drag it instead and it springs back.

![Five numbered stops on the desktop, from the clock to the volume meters](docs/previews/menu.webp)

<img src="docs/previews/ui/n1.svg" width="24" align="absmiddle" alt="1"> **Clock** · Press <kbd>Enter</kbd> to open the menu, <kbd>1</kbd>–<kbd>6</kbd> to choose and <kbd>Esc</kbd> to go back.

<img src="docs/previews/ui/n2.svg" width="24" align="absmiddle" alt="2"> **Now playing** · Hover over the title to skip or pause. Click the progress line to seek.

<img src="docs/previews/ui/n3.svg" width="24" align="absmiddle" alt="3"> **Mods** · Check which [mods](#mods) are active without opening settings.

<img src="docs/previews/ui/n4.svg" width="24" align="absmiddle" alt="4"> **Player card** · Click to change your name and picture. Time spent at the unlocked desktop earns levels.

<img src="docs/previews/ui/n5.svg" width="24" align="absmiddle" alt="5"> **Volume** · Scroll on the desktop for master volume. Scroll over music or effects to adjust just that channel.

<details>
<summary><strong>Try the launcher, search and panel shortcuts</strong></summary>

![The launcher, music list, player controls and desktop menus](docs/tour.jpg)

| Press | What happens |
| --- | --- |
| <kbd>Meta</kbd> | Open the app wheel. Type to filter, use the arrows to browse and press Enter to launch. Right-click for actions or recent files. |
| <kbd>Tab</kbd> / <kbd>F2</kbd> | Switch categories or pick at random in the launcher and music list. |
| <kbd>Alt</kbd> + <kbd>Space</kbd> | Search for an app, a file or a setting. Try `=12*7`, and press Enter to copy the answer. KDE’s own search stays on Alt+F2. |
| <kbd>Meta</kbd> + <kbd>E</kbd> | Open Dolphin. |
| <kbd>Space</kbd> | Play or pause from the desktop. |
| <kbd>Z</kbd> <kbd>X</kbd> <kbd>C</kbd> <kbd>V</kbd> <kbd>B</kbd> | Previous, play, pause, stop and next. |

![Search results and the panel clock’s calendar](docs/panel.jpg)

Middle-click the panel player to pause, scroll to skip or click to choose which player to control. Click the clock for a calendar.

</details>

## <img src="docs/previews/ui/hit-skins.svg" width="44" align="absmiddle" alt="">Skins

**Drop an `.osk` onto the desktop.** Its hit circle becomes your clock. The numbers, pointer, trail, window frames, panels and sounds change with it.

<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/skins.avif">
  <img src="docs/previews/skins.webp" width="100%" alt="The same clock in five looks, from the built-in pink circle to a glowing ember">
</picture>

<sub>Built-in · Neon Grid · Papercut · Tidepool · Ember. The four example skins were made for this tour.</sub>

<a name="mix-skins"></a><a name="sounds-and-the-pointer"></a>

Open **Settings → Skin** and choose **Try on**. You have 30 seconds to press **Keep** before your old skin returns.

<details>
<summary><strong>Mix a skin, save a loadout and export it</strong></summary>

![Skin selection and visualiser settings](docs/settings.jpg)

1. **Find a skin.** Double-click an `.osk`, paste a download link under **Skin**, or export one from osu!lazer. Plectrum also finds local osu!stable skins.
2. **Mix the parts.** Keep one skin’s cursor, borrow another’s digits and choose a different hit sound. Pinned parts survive a skin change.
3. **Save a loadout.** Give the combination a name and switch back with **Wear**. **Save as .osk** exports it to Downloads. Check the original artists’ terms before sharing.

```sh
plectrum skins
plectrum skin random
plectrum skin default
```

[Skin files, pointer trails and per-event sounds](docs/guide.md#skins)

</details>

## <img src="docs/previews/ui/hit-mods.svg" width="44" align="absmiddle" alt="">Mods

**Settings → Mods** changes how the desktop behaves. Try **Hidden + Flashlight** to tuck the panel away and dim everything except the active window.

| Mod | What changes |
| --- | --- |
| <img src="docs/previews/ui/mod-ez.svg" width="38" align="absmiddle" alt="EZ"> **Easy** | Larger text and pointer, slower animations. |
| <img src="docs/previews/ui/mod-hr.svg" width="38" align="absmiddle" alt="HR"> **Hard Rock** | Higher contrast and opaque windows. |
| <img src="docs/previews/ui/mod-hd.svg" width="38" align="absmiddle" alt="HD"> **Hidden** | Panels appear when you touch a screen edge. |
| <img src="docs/previews/ui/mod-fl.svg" width="38" align="absmiddle" alt="FL"> **Flashlight** | Background windows dim. |
| <img src="docs/previews/ui/mod-dt.svg" width="38" align="absmiddle" alt="DT"> **Double Time** | Animations run at twice the speed. |
| <img src="docs/previews/ui/mod-nc.svg" width="38" align="absmiddle" alt="NC"> **Nightcore** | Music plays at 1.5× with a higher pitch. |
| <img src="docs/previews/ui/mod-dc.svg" width="38" align="absmiddle" alt="DC"> **Daycore** | Music plays at 0.75× with a lower pitch. |
| <img src="docs/previews/ui/mod-rx.svg" width="38" align="absmiddle" alt="RX"> **Relax** | Desktop sounds go quiet and motion calms down. |
| <img src="docs/previews/ui/mod-ap.svg" width="38" align="absmiddle" alt="AP"> **Autopilot** | Change skins at login, daily or between day and night. |

Nightcore and Daycore only affect Plectrum’s player. They’re mutually exclusive, as are Easy and Hard Rock.

<a name="more-than-one-screen"></a>

## <img src="docs/previews/ui/hit-screens.svg" width="44" align="absmiddle" alt="">Screens

**Give each monitor a job.** Right-click a screen to choose its role. The triangles travel across the whole desk, and only the outside edges flash on the beat.

<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/desk.avif">
  <img src="docs/previews/desk.webp" width="100%" alt="A leaderboard on the left monitor, the menu in the middle and a visualiser on the right">
</picture>

Drag the current song from the top right onto another monitor to take it over with a visualiser. Use the button in the corner to switch back.

**Pick a screen to preview**

<details name="screen">
<summary><strong>Song select</strong></summary>

Browse covers, map details and the next three songs. Click a track to play it.

![Song select on a second monitor](docs/previews/songs.webp)

</details>

<details name="screen">
<summary><strong>Leaderboard</strong></summary>

Rank apps by time in the foreground. Three hours earns SS. The combo counts consecutive days of use.

![Leaderboard on a second monitor](docs/previews/board.webp)

</details>

<details name="screen">
<summary><strong>Visualiser</strong></summary>

Use any of the [six styles](#music) over the song’s background.

![Visualiser on a second monitor](docs/previews/visualiser.webp)

</details>

<details name="screen">
<summary><strong>Results</strong></summary>

See today’s play time, songs and terminal score. Command accuracy and combos come from the [zsh prompt](#terminal).

![Results on a second monitor](docs/previews/results.webp)

</details>

<details name="screen">
<summary><strong>Big clock</strong></summary>

Read the time and date across the room. The ring fills over the hour.

![Big clock on a second monitor](docs/previews/clock.webp)

</details>

<details name="screen">
<summary><strong>Now playing</strong></summary>

Keep the cover, tempo, progress and playback controls in sight.

![Now playing on a second monitor](docs/previews/playing.webp)

</details>

<details name="screen">
<summary><strong>Calm</strong></summary>

Keep just the triangles or your skin’s background.

![Calm on a second monitor](docs/previews/calm.webp)

</details>

[Rearrange a screen, give it a separate skin or change its colours](docs/guide.md#more-than-one-screen)

<a name="music-from-other-apps"></a>

## <img src="docs/previews/ui/hit-music.svg" width="44" align="absmiddle" alt="">Music

**Play a beatmap and the desktop follows its timing.** The background changes to the map’s artwork. When kiai kicks in, the triangles speed up and the edges flash left and right.

<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/vis.avif">
  <img src="docs/previews/vis.webp" width="100%" alt="Six visualisers in motion, from spectrum bars to a combo scored on each beat">
</picture>

Choose **bars**, a **ring** around the cover, a **waveform**, a **kiai fountain**, **mania** lanes or **judgements**. In the last style, the music plays for you. Each beat earns a 300, 100, 50 or miss based on its strength.

<details>
<summary><strong>Where the music comes from</strong></summary>

Plectrum plays your Music folder and local osu!stable beatmaps. Add more folders under **Settings → Music**. Their songs appear without a restart. Pick a map to hear it from its preview point. The next track starts at the beginning.

Start a song in Spotify or a browser and Plectrum fades out its own player. The clock follows the new audio. Without beatmap timing, it takes a few seconds to find the pulse.

The list also picks up library folders from other players, recently played Spotify items and videos your browser shares through media controls. Spotify tracks play in Spotify. [Sources, local history and how to opt out](docs/guide.md#music-from-other-apps)

</details>

## <img src="docs/previews/ui/hit-taskbar.svg" width="44" align="absmiddle" alt="">Taskbar

**Your apps are the hit circles.** They take the skin's combo colours, an approach circle closes in while an app starts, and the window in front moves with the beat.

![The taskbar settings, the four styles and the live pictures of an app's windows](docs/taskbar.jpg)

Pick **Hit circles**, **Slider**, **Plates** or **Just icons** under **Settings → Taskbar**. Every change shows at once.

<details>
<summary><strong>What the taskbar can do</strong></summary>

| Do this | What happens |
| --- | --- |
| Point at an app | Live pictures of its windows. Point at one to look at that window alone, click to go there. |
| Scroll | Go from window to window. |
| Middle-click | Open another window. |
| Right-click | Recent files, the app's own actions, window options and pinning. |
| Drag | Put your apps in a new order. |
| Drop a file on an app | Open the file with it. |
| <kbd>Meta</kbd> + <kbd>1</kbd>–<kbd>9</kbd> | Open or switch to that app. |

Unread counts and copy or download progress show on the icon. Colours, size, window titles, place, grouping and what a middle click does are all in the settings.

</details>

## <img src="docs/previews/ui/hit-windows.svg" width="44" align="absmiddle" alt="">Windows

**Grab Dolphin by the title bar.** The window bends as you swing it, then bounces back when you let go. Resizing stays steady.

<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/windows.avif">
  <img src="docs/previews/windows.webp" width="100%" alt="A themed Dolphin window flexes as it moves across the clock">
</picture>

Turn off **Wobbly Windows** under KDE’s **System Settings → Desktop Effects** to keep the frames without the bounce.

## <img src="docs/previews/ui/hit-terminal.svg" width="44" align="absmiddle" alt="">Terminal

**Every successful command is a 300.** Watch what happens to the combo when `make test` comes out as `make tset`.

<picture>
  <source media="(prefers-reduced-motion: no-preference)" type="image/avif" srcset="docs/previews/term.avif">
  <img src="docs/previews/term.webp" width="100%" alt="A translucent kitty window shows a zsh combo climbing until a mistyped command breaks it">
</picture>

The zsh prompt shows your branch, virtual environment and the runtime of commands that take at least two seconds. A failure shows the exit code. <kbd>Ctrl</kbd> + <kbd>C</kbd> and <kbd>Ctrl</kbd> + <kbd>Z</kbd> spare your combo.

Konsole and kitty pick up skin colours even in open windows. [Keep your own prompt or adjust transparency](docs/guide.md#terminal)

## <img src="docs/previews/ui/hit-leave.svg" width="44" align="absmiddle" alt="">Undo

**Export any mixes you want to keep first.** Uninstall removes Plectrum’s imported skins, settings and local statistics.

```sh
plectrum uninstall
```

Log out and back in. Plectrum restores the saved desktop and panel layout. Installed packages and osu!lazer stay. [NixOS and removal details](docs/guide.md#undo)

---

<a name="licence"></a><a name="change-things"></a><a name="good-to-know"></a>

<p align="center">
  <a href="#install">Install</a> · <a href="docs/guide.md">Full guide</a> · <a href="docs/guide.md#change-things">Configuration</a> · <a href="docs/guide.md#good-to-know">Privacy</a> · <a href="docs/guide.md#licence">Licences and credits</a>
</p>

<sub>The silent previews use Plectrum’s interface with sample songs and stats. The visualisers follow the bundled track <em>Open Tuning</em>. Plectrum is independent of osu! and ppy.</sub>
