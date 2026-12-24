# Sea glass shaders

`design/mockup.html` runs these files. They are **not installed yet** and have not run on a real machine.

| File | For | Does |
| --- | --- | --- |
| `acrylicfinish.frag` | Hyprland, in place of the `acrylic` blur variant | Bends the blurred background through an uneven surface, keeps its color, holds back white pages, and lights the terminal |
| `light.glsl` (`sgCard`) | A Qt effect on the launcher, dropdowns and dock | The same light on a card: off-white, from the top right, with a faint glow along the top |
| `relief.glsl` | Both | The surface: calm swells and a very fine grain |

`relief.glsl` and `light.glsl` must be pasted in at the `//@relief` and `//@light` lines before Hyprland can load the file.

- Hyprland 0.57.2 looks for `~/.config/hypr/shaders/<name>` before it uses its built-in shader of that name. The file compiles together with the include files from that package.
- Hyprland tells the shader the shape of a window, but not of a card inside a shell panel. That is why a card's light has to be drawn in Qt, which does know it, and why only the terminal bends the background along its rim.
- The line of light around windows and cards needs no shader: it is a border gradient.
- To check on a real machine: that the light on the terminal comes from the top, not the bottom. The direction of `gl_FragCoord.y` could not be verified without running Hyprland.
- Overriding built-in shaders is not a documented Hyprland feature. An update can change what the file must look like, so check it after every Hyprland update.
