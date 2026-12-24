# Sea Glass shader, version 2 (prototype)

Not installed. `install.sh`, the theme and version 1 in the folder above do not use anything in here; `design/mockup.html` runs these files under "Zeeglas v2". They have **not run in Hyprland**.

Version 1 is a flat blur with a bend along the rim. Version 2 treats a pane as a slab with a thickness, and gets the look from that.

| What you see | Where it comes from |
| --- | --- |
| The rim shifts what is behind it, more on thicker glass | Snell's law, index 1.52, through a convex rim (`refract` in `sgSlab`) |
| The rim mirrors what lies next to the window | Fresnel, in Schlick's approximation, plus some extra (ours, not physics) |
| Thick glass is darker and keeps color better | Beer-Lambert: `exp(-distance)`. The glass has no color, so it follows the background (ours: real glass has a fixed color) |
| Matte, and wider with thickness | Scatter by a rough surface, as a spread around the shifted ray |
| A glow in the bottom left corner, in the color of what is behind | Light from the top right that gathers where the far rim turns it to the eye. A painted shape, not traced light |
| Darker rim on the other sides | The same rim bending light away from the eye |

## In Hyprland 0.57.2 (read in its source)

- **Can:** all of it on windows that are see-through themselves, such as the terminal. The shader gets the window's place, size and corners, and the picture of the whole monitor.
- **Thickness without reinstalling:** the shader reads it from `decoration:blur:acrylic:bulb` (4 to 48 here), so it can change live. It is one value for all windows: Hyprland has no window rule for it.
- **Reach:** at most 48 screen pixels around a point, or old picture shows up when only part of the screen is redrawn. That is 48 pixels at scale 1, but 24 at scale 2, so the lens is weaker there. `SG_FARTHEST` keeps to it.
- **Neighbors:** the shader sees only what is drawn before the window. The color of a window that is drawn later does not reach it.
- **Cannot:** a lens in the launcher, dropdowns and dock. Hyprland passes the box of the layer they lie on, not of the card. `sgCard2` gives them light and shade in Qt, which cannot see the background. A lens there needs a Hyprland plugin of our own.

To put it in the theme later: let `shaders/build` paste in `slab.glsl` at `//@slab`, wrap `sgCard2` in a Qt effect like `../card.frag`, and add the thickness to `[glass]`.
