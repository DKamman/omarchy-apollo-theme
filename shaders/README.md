# Sea glass shaders

`install.sh` puts these files in place and `design/mockup.html` runs them. They have **not run on a real machine** yet.

| File | For | Does |
| --- | --- | --- |
| `acrylicfinish.frag` | Hyprland, in place of the `acrylic` blur variant | Bends the blurred background through an uneven surface, keeps its color, holds back white pages, and lights the terminal |
| `card.frag` with `light.glsl` | A Qt effect on the launcher, dropdowns and dock | The same light on a card: off-white, from the top right, with a faint glow along the top |
| `relief.glsl` | Both | The surface: calm swells and a very fine grain |

`build` pastes `relief.glsl` and `light.glsl` in at the `//@relief` and `//@light` lines. After changing `card.frag`, `light.glsl` or `relief.glsl`, run `shaders/build card` and commit `shell/card.frag.qsb`.

- Hyprland 0.57.2 looks for `~/.config/hypr/shaders/<name>` before it uses its built-in shader of that name. The file compiles together with the include files from that package.
- Hyprland tells the shader the shape of a window, but not of a card inside a shell panel. That is why a card's light has to be drawn in Qt, which does know it, and why only the terminal bends the background along its rim.
- The line of light around windows and cards needs no shader: it is a border gradient.
- To check on a real machine: that the light on the terminal comes from the top, not the bottom. Hyprland's own rounding code counts `gl_FragCoord.y` from the top, so `build` sets `SG_UP` to -1; if it is wrong, make it 1.
- The shader gets one scale, that of the sharpest monitor. Run `install.sh` again after changing a monitor's scale.
- Overriding built-in shaders is not a documented Hyprland feature. An update can change what the file must look like, so check it after every Hyprland update.
