-- Sea Glass: needs Hyprland 0.57 (Omarchy 4.6.1) for the frost blur.

hl.config({
  general = {
    gaps_out = 0,
    gaps_in = 2, -- counted per window, so 4px between two windows
    border_size = 1,
    col = {
      active_border = "rgba(ffffff66)",
      inactive_border = "rgba(ffffff29)",
    },
  },
  group = {
    col = {
      border_active = "rgba(ffffff66)",
      border_inactive = "rgba(ffffff29)",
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
    -- The white inset glow that gives the glass its thickness.
    glow = {
      enabled = true,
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
    blur = {
      enabled = true,
      variant = "frost",
      size = 8,
      passes = 3,
      noise = 0.03,
      brightness = 0.85,
      vibrancy = 0.35,
      popups = true,
      -- Fine grain without visible waves, like tumbled glass.
      glass = { refraction = 5.0, size = 8.0, roughness = 0.25 },
    },
  },
})

-- Frost behind the shell. ignore_alpha sits above the dim layer (0.25) and
-- below the panels (0.6), so only the panels themselves are frosted.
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
