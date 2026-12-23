# Sea Glass for Omarchy

A frosted sea glass look for [Omarchy](https://omarchy.org), with its own dock. This one repo installs and sets up everything: the theme, the shell plugins, the UI font, and later the apps. "Sea Glass" is a working name.

> **Status:** first version, not yet run on a real Omarchy machine. Make a snapshot with `omarchy snapshot create` before you install.

## Install

Needs Omarchy 4.6.1 or newer (Hyprland 0.57).

```bash
./install.sh            # install or update
./install.sh --check    # report what is and isn't in place
./uninstall.sh          # restore the settings you had
```

## What you get

- **Glass.** The launcher, menus, bar dropdowns, notifications and terminal are frosted and see-through. Apps such as Firefox stay solid. Every window has a soft white inset glow.
- **Windows.** 10px macOS-like corners, no gap at the screen edge, 4px between windows.
- **Bar.** No background, white icons, and a dark gradient behind it.
- **Dock.** Pinned apps first, then a group per workspace with its open apps. Click a group to go to that workspace and an app to go to its window. Right-click an app to pin it, unpin it, or close its window. The dock hides when windows are open; touch the bottom edge to bring it back.
- **Inter** for all UI text. The terminal keeps its own font.

## Layout

| Folder | What is in it |
| --- | --- |
| `theme/` | Colors, windows, shell surfaces, terminal, wallpaper |
| `plugins/` | One folder per shell plugin; the installer picks up every folder with a `manifest.json` |
| `apps/` | For later: one folder per app with its own `install.sh` and `uninstall.sh`, run by the main ones |
| `fonts/` | The rule that gives the shell, and only the shell, Inter |
| `design/mockup.html` | Clickable mockup; open it in a browser |
| `tests/` | `node --test tests/dock.test.mjs` |

## Known limits

- Hyprland draws the inset glow on windows only. The dock draws its own. Omarchy's launcher and dropdowns get a light glass rim instead, until they are replaced by plugins of our own.
- Pinned apps are stored in `~/.config/sea-glass/dock.json`. Pins from Omarchy's own dock are not carried over.
