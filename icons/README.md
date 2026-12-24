# Sea Glass icons

Our own app icons: a colored tile per app with an off-white symbol, in flat shapes with depth from a gradient, a thin rim of light at the top right and a soft shadow at the bottom left.

| Drawing | Used for |
| --- | --- |
| `files` | Files (`folio`) |
| `browser` | Omarchy's Browser entry, and the browser you have set as default |
| `terminal` | Omarchy's Terminal entry, and the terminal you have set as default |
| `launcher` | The launcher button in our dock, as `sea-glass-launcher` |

Run `icons/install.sh && omarchy restart shell` after you choose another default browser or terminal.

## How it works

Omarchy has icon sets (`omarchy icons`). The installer makes the set `sea-glass` in `~/.config/omarchy/icons` and selects it. Apps without a drawing here keep Omarchy's own (the Papercraft set), linked in so they take this theme's colors. `icons/uninstall.sh` goes back to the set you had.

## Adding an app

1. Add a drawing to `build.mjs` and run `node icons/build.mjs`.
2. Add a line in `install.sh`: `use <drawing> <icon name>`. The icon name is the `Icon=` in the app's `.desktop` file.

Use paths and linear gradients only; Qt, which draws the icons in the shell, does not handle SVG filters, masks and clip paths well.
