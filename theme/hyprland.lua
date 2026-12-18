-- Apollo: thin translucent #ededed borders, 9px corners, 2px between windows,
-- a soft shadow, and a macOS Spaces-like horizontal slide between workspaces.
local active_border_color = "rgba(ededed66)"
local inactive_border_color = "rgba(ededed29)"

hl.config({
  general = {
    gaps_in = 1,
    gaps_out = 0,
    border_size = 1,
    col = {
      active_border = active_border_color,
      inactive_border = inactive_border_color,
    },
  },
  group = {
    col = {
      border_active = active_border_color,
      border_inactive = inactive_border_color,
    },
  },
  decoration = {
    rounding = 9,
    shadow = {
      enabled = true,
      range = 30,
      render_power = 3,
      offset = "0 14",
      color = "rgba(0000004d)",
    },
    blur = {
      enabled = true,
      size = 8,
      passes = 3,
      vibrancy = 0.5,
      popups = true,
    },
  },
})

-- Frost behind the bar's popups. ignore_alpha keeps the clear bar itself unblurred.
hl.layer_rule({ match = { namespace = "^omarchy-bar$" }, blur = true, blur_popups = true, ignore_alpha = 0.2 })
-- Frost behind Apollo's dock: the shelf, the tooltip, and also each workspace's
-- faint box on an empty workspace (white at 6%), hence the low ignore_alpha.
-- The rest of the dock's surface is fully clear and stays unblurred.
hl.layer_rule({ match = { namespace = "^apollo-dock$" }, blur = true, ignore_alpha = 0.03 })

-- Fast start, soft landing: cubic-bezier(.25,.9,.3,1), about 0.6s.
hl.curve("apolloSlide", { type = "bezier", points = { { 0.25, 0.9 }, { 0.3, 1 } } })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "apolloSlide", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "apolloSlide", style = "slidevert" })

-- Inter on the summoned shell surfaces (Omarchy menu, polkit, clipboard,
-- emojis). The bar's own widgets keep the system font; Apollo's widgets set
-- Inter themselves. Takes effect when the shell next starts.
hl.env("OMARCHY_MENU_FONT", "Inter")
