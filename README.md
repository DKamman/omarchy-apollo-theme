# Apollo: a macOS-inspired theme for Omarchy

Apollo is a theme for [Omarchy](https://omarchy.org) 4.x (Hyprland with the Quickshell-based omarchy-shell). It gives you:

- **A macOS-inspired palette**: Apple's dark-mode system colors for the terminal, on glass-dark `#202028` with `#ededed` text.
- **Glass windows**: 1px translucent `#ededed` borders, 9px corners, 2px between windows, a soft shadow, and Omarchy's Glassy Windows mode.
- **A Spaces-like workspace slide**: a horizontal slide of about 0.6s that starts fast and lands softly.
- **A clear top bar** over a soft dark gradient, with:
  - the Omarchy logo (opens the Omarchy menu), as in stock Omarchy;
  - the focused app's name in bold, macOS-style ("Bureaublad" on an empty workspace);
  - a **rolling clock**: `vr 18 dec` on an empty workspace, rolling up to `vr 18 dec 20:19` once a window opens.
- **A desktop flip clock**: large and centred, hours and minutes on two split-flap cards that flip each minute,, shown only on an empty workspace, under the windows.
- **A dock that groups apps per workspace**. It sits on the wallpaper on an empty workspace, slides away once a window opens, and comes back on a frosted shelf when the pointer touches the bottom edge.
- **An aerial-style video wallpaper**:
  - slow motion while locked;
  - a stop when the screens sleep;
  - a short burst of speed on unlock, then it rolls to a stop on a frame that stays as your desktop.

The design reference is [`design/omarchy-theme-lab.html`](design/omarchy-theme-lab.html) (open it in a browser). The full spec, with the decisions taken while building, is in [`design/DESIGN.md`](design/DESIGN.md) (Dutch).

## Install

You need Omarchy 4.x with `jq`, `ffmpeg`, `curl` and `unzip` (all standard on Omarchy), plus a video for the wallpaper. Calm, slow landscape or ocean footage works best; 4K h264 is fine. The repo ships no media.

```bash
git clone https://github.com/DKamman/omarchy-apollo-theme
cd omarchy-apollo-theme
./install.sh --video ~/Videos/your-aerial.mp4
```

The installer:

- downloads **Inter** into `~/.local/share/fonts/Inter` if it is missing (it asks first; `--yes` skips the question);
- installs the theme to `~/.config/omarchy/themes/apollo`. The video is linked there, not copied, and two stills are taken from it as fallback backgrounds;
- installs the shell plugins `apollo.desktop`, `apollo.menubar`, `apollo.clock` and `apollo.dock` to `~/.config/omarchy/plugins/`;
- rearranges the bar, turns the native dock off, and switches windows to glassy;
- installs `apollo-wallpaperd` (a user systemd service) and a drop-in for Omarchy's `owed.service`;
- applies the theme and restarts the shell.

Run it again at any time to update. It is idempotent. Leave out `--video` and it keeps the video you linked before.

The first run saves everything it changes to `~/.local/state/apollo-theme/backup/`. That includes `shell.json`, `hypr/looknfeel.lua`, the previous theme, the dock visibility, the window transparency and the corner style.

## Uninstall

```bash
./uninstall.sh              # or: ./uninstall.sh --keep-theme
```

This stops and removes the wallpaper daemon and the `owed` drop-in, and removes the plugins. It then restores the backed-up settings, switches back to your previous theme, and removes the theme folder. Inter stays in `~/.local/share/fonts/Inter`; delete that folder if you don't want it.

Omarchy can also roll back a whole system snapshot. Make one before installing with `omarchy snapshot create`.

## Tuning the wallpaper

Edit `~/.config/apollo-theme/wallpaper.toml` (lock speed, boost, durations), then run:

```bash
systemctl --user kill -s HUP apollo-wallpaperd
```

To rehearse the transitions without locking your session:

```bash
echo lock  > $XDG_RUNTIME_DIR/apollo-wallpaper-test   # slow motion
echo sleep > $XDG_RUNTIME_DIR/apollo-wallpaper-test   # stop
echo desk  > $XDG_RUNTIME_DIR/apollo-wallpaper-test   # unlock: boost, then roll to a stop
rm $XDG_RUNTIME_DIR/apollo-wallpaper-test             # back to the real session state
```

The video lives wherever you keep it. The theme's `backgrounds/1-aerial.mp4` is only a symlink to it. The playback position is saved in `~/.local/state/apollo-theme/wallpaper.json`.

## Language

The app name, the dock tooltips and the clock follow Omarchy's language. The installer pins them to Dutch, the language of the design: `"language": "nl"` on `apollo.menubar` and on the `apollo.dock` entry in `plugins[]`, and `"locale": "nl-NL"` on `apollo.clock` in `~/.config/omarchy/shell.json`. Remove those keys to follow Omarchy's own setting. Strings ship in English and Dutch (`i18n/`).

## How it differs from stock Omarchy

| Area | Stock Omarchy | Apollo |
| --- | --- | --- |
| Bar background | opaque, glassy or clear (clear picks its text color from the wallpaper) | "opaque" made fully transparent by the theme, so the text is always `#ededed`; the gradient behind it comes from `apollo.desktop` |
| Bar left | Omarchy logo + workspace switcher | Omarchy logo + `apollo.menubar` (bold app name); no workspace switcher |
| Bar clock | `omarchy.clock` in the centre | `apollo.clock` at the far right; the rest of the centre (indicators, elsewhen, weather, updates) stays |
| Dock | `omarchy.dock`: pinned and running apps, app grid, minimizing | turned off; `apollo.dock` groups running apps per workspace (derived from `omarchy.dock`'s window bookkeeping, without pinning, launching, the app grid or minimizing) |
| Desktop | wallpaper only | `apollo.desktop`: big clock and gradients on the desktop layer |
| Wallpaper | `owe` plays a video at normal speed and pauses by its own policy | `owe` with an mpv IPC socket; `apollo-wallpaperd` drives the speed |
| Windows | theme borders, gaps 5/10, sharp corners | gaps 1/0, 9px corners, shadow, glassy mode, Spaces-like slide |

## Known limitations

- **No app menus.** Wayland apps don't publish their menus and Hyprland has no global-menu support, so the bar shows only the app's name, not its menus.
- **Terminal blur.** foot only asks Hyprland for blur when its own background is see-through, so the theme ships a `foot.ini` with `alpha=0.99` + `blur=yes` (the Glassy window rule does the real fading). Terminals opened before installing need a restart.
- **Glass level.** Omarchy's Glassy Windows mode loads after the theme, so windows get its 75% opacity and 4×2 blur rather than the spec's 78% and 8×3.
- **Fonts.** Inter is used by Apollo's widgets and, after your next login, by the Omarchy menu, polkit, clipboard and emoji picker (`OMARCHY_MENU_FONT`). Omarchy's built-in bar icons and settings panels follow the system monospace font, which also drives the terminals, so they stay monospace.
- **The top gradient is under windows**, not over them: it lives on the desktop layer.
- **Lock screen.** It is out of scope for this version and left as it is. A lock screen that draws the wallpaper as an image can't show a video, so the slow-motion wallpaper behind the lock only shows with a translucent lock screen. That is the next iteration.
- **Plugin changes need a shell restart.** omarchy-shell runs with its file watcher off, so after editing a plugin run `omarchy-restart-shell`.
- **Virtual displays.** On a headless or virtual display (e.g. Sunshine), `owe` may think the screens are off and pause the video. `apollo-wallpaperd` keeps the speed it wants regardless.
