-- Sea Glass: needs Hyprland 0.57 (Omarchy 4.6.1) for its blur variants.

-- Our own glass shader, or Hyprland's frost. ./install.sh --glass sets this: the
-- shader takes the place of the "acrylic" variant, so it has to be in place.
local own_glass = true

-- The light falls in at the top right, and so the rim is brightest there.
local rim = { colors = { "rgba(fff6e86b)", "rgba(fff6e821)", "rgba(ffffff12)" }, angle = 135 }
local rim_inactive = { colors = { "rgba(fff6e840)", "rgba(fff6e817)", "rgba(ffffff0d)" }, angle = 135 }

local blur = {
  enabled = true,
  noise = 0.03,
  brightness = 0.85,
  popups = true,
}
if own_glass then
  blur.variant = "acrylic"
  blur.size = 6
  blur.passes = 4
  blur.vibrancy = 0.5
  -- Our shader has its own bend. This tells Hyprland how far it reads around a
  -- pixel, so it redraws enough when something behind the glass moves.
  blur.acrylic = { refraction = 48, clarity = 0 } -- 48 is the most it takes
else
  blur.variant = "frost"
  blur.size = 8
  blur.passes = 3
  blur.vibrancy = 0.35
  -- Fine grain without visible waves, like tumbled glass.
  blur.glass = { refraction = 5.0, size = 8.0, roughness = 0.25 }
end

hl.config({
  general = {
    gaps_out = 0,
    gaps_in = 2, -- counted per window, so 4px between two windows
    border_size = 1,
    col = {
      active_border = rim,
      inactive_border = rim_inactive,
    },
  },
  group = {
    col = {
      border_active = rim,
      border_inactive = rim_inactive,
    },
  },
  decoration = {
    -- macOS window corners: a 10px radius that eases into the straight edge.
    rounding = 10,
    rounding_power = 2.6,
    -- App content stays solid; only surfaces that are see-through themselves
    -- (the terminal, the shell's panels) show the frost.
    active_opacity = 1.0,
    inactive_opacity = 1.0,
    -- With frost, a white inset glow gives the glass its thickness.
    glow = {
      enabled = not own_glass,
      range = 14,
      render_power = 3,
      color = "rgba(ffffff38)",
      color_inactive = "rgba(ffffff1f)",
    },
    shadow = {
      enabled = true,
      range = 30,
      render_power = 3,
      offset = "0 12",
      color = "rgba(04141a59)",
    },
    blur = blur,
  },
})

-- Frost behind the shell. ignore_alpha sits above the dim layer (0.25) and
-- below the panels (0.46), so only the panels themselves are frosted.
hl.layer_rule({
  name = "seaglass-shell",
  match = { namespace = "^omarchy-(bar|keyboard-panel|menu|dock-apps|clipboard|emojis|polkit|notifications|reminders|osd|network-qr|image-selector)$" },
  blur = true,
  blur_popups = true,
  ignore_alpha = 0.4,
})
hl.layer_rule({
  name = "seaglass-dock",
  match = { namespace = "^seaglass-dock$" },
  blur = true,
  ignore_alpha = 0.2,
})

hl.curve("seaglassSlide", { type = "bezier", points = { { 0.25, 0.9 }, { 0.3, 1 } } })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "seaglassSlide", style = "slide" })

-- Inter on the launcher, menus, clipboard and password prompt.
hl.env("OMARCHY_MENU_FONT", "Inter")
