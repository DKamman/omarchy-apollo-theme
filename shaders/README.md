# Sea glass shaders

`design/mockup.html` runs these files. They are **not installed yet** and have not run on a real machine.

Hyprland 0.57.2 looks for `~/.config/hypr/shaders/<name>` before it uses its built-in shader of that name. Two files are written for that:

| File | Replaces | Does |
| --- | --- | --- |
| `acrylicfinish.frag` | the `acrylic` blur variant | Bends and scatters the blurred background through an uneven surface |
| `inner_glow.frag` | `decoration.glow` | Light caught in the rim of a window, wide in one place and thin in the next |

`relief.glsl` (the surface) and `rim.glsl` (the rim light) are shared. They must be pasted in at the `//@relief` and `//@rim` lines before Hyprland can load the files.

- Both files compile together with the include files from the Hyprland 0.57.2 package.
- Hyprland tells the shader the shape of a window, but not of a card inside a shell panel. So the background bends along the rim of the terminal only. The launcher, dropdowns and dock need `rim.glsl` (`sgCard`) as a Qt effect for their rim, inner light and powder; it compiles with Qt's `qsb`.
- Overriding built-in shaders is not a documented Hyprland feature. An update can change what the files must look like, so check them after every Hyprland update.
