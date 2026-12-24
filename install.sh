#!/usr/bin/env bash
# Install or update everything in this repo: the theme, the shell plugins, the
# UI font, and later the apps. Safe to run again.
#
#   ./install.sh                 install or update
#   ./install.sh --glass frost   the same, with Hyprland's own frosted glass
#   ./install.sh --glass own     back to our own glass shader (the default)
#   ./install.sh --check         change nothing; report what is and isn't in place
#
# The first run saves the settings it changes; ./uninstall.sh restores them.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR="$HOME/.config/omarchy/themes/sea-glass"
PLUGIN_DIR="$HOME/.config/omarchy/plugins"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
LOOKNFEEL="$HOME/.config/hypr/looknfeel.lua"
FONT_RULE="$HOME/.config/fontconfig/conf.d/60-sea-glass.conf"
GLOW=/usr/local/lib/sea-glass/inset-glow
TEXT=/usr/local/lib/sea-glass/soft-text
LOCK=/usr/local/lib/sea-glass/lock-face
FACE=/usr/local/lib/sea-glass/lock
HOOK=/etc/pacman.d/hooks/sea-glass.hook
CARD=/usr/local/lib/sea-glass/card.frag.qsb
SHADER="$HOME/.config/hypr/shaders/acrylicfinish.frag"
CHOICE="$HOME/.config/sea-glass/glass"
BACKUP="$HOME/.local/state/sea-glass/backup"

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

hyprland_version() { hyprctl version -j | jq -r .version; }
glass() { cat "$CHOICE" 2>/dev/null || echo own; }
our_shader() { grep -qs '^// sea-glass:' "$SHADER"; }
plugins() { for m in "$REPO"/plugins/*/manifest.json; do basename "$(dirname "$m")"; done; }

check() {
  local ok=0 p
  report() { if "${@:2}" >/dev/null 2>&1; then echo "ok       $1"; else echo "MISSING  $1"; ok=1; fi; }
  echo "Hyprland $(hyprland_version)"
  report "theme files" test -f "$THEME_DIR/hyprland.lua"
  report "font Inter" sh -c 'fc-list :family=Inter | grep -q .'
  report "font rule for the shell" test -f "$FONT_RULE"
  echo "Glass: $(glass)"
  if [[ $(glass) == own ]]; then
    report "glass shader for Hyprland" our_shader
    report "Hyprland uses it" sh -c "hyprctl getoption decoration:blur:variant | grep -q acrylic"
    report "light for the launcher, dropdowns and dock" test -f "$CARD"
  fi
  report "light on the launcher and dropdowns" "$GLOW" check
  report "lighter headings, calm hovers, squarer switches, opening animation" "$TEXT" check
  report "lock screen" "$LOCK" check
  report "lock screen files" diff -rq "$REPO/shell/lock" "$FACE"
  report "all return after updates" cmp -s "$REPO/shell/sea-glass.hook" "$HOOK"
  report "icon set" bash "$REPO/icons/install.sh" --check
  for p in $(plugins); do
    report "plugin $p installed" omarchy plugin validate "$PLUGIN_DIR/$p"
    [[ $p != seaglass.unlock ]] || continue # only on screen behind the lock
    report "plugin $p on screen" sh -c "hyprctl layers | grep -q '${p/./-}'"
  done
  echo; echo "Hyprland config errors:"; hyprctl configerrors
  echo; echo "Layers on screen (the frost rules match on these names):"
  hyprctl layers | grep -o 'namespace: [^,]*' | sort -u
  return $ok
}

case ${1:-} in
  "") ;;
  --check) check; exit ;;
  --glass)
    [[ ${2:-} == own || ${2:-} == frost ]] || die "--glass takes own or frost"
    mkdir -p "$(dirname "$CHOICE")"
    echo "$2" >"$CHOICE"
    ;;
  -h | --help) sed -n '2,10p' "$0"; exit ;;
  *) die "unknown option: $1" ;;
esac

# ------------------------------------------------------------ requirements --
for c in omarchy hyprctl jq fc-list; do command -v "$c" >/dev/null || die "missing command: $c"; done
[[ -f $SHELL_JSON ]] || die "no $SHELL_JSON; this needs Omarchy 4.6.1 or newer"
version=$(hyprland_version)
[[ $(printf '%s\n' 0.57.0 "$version" | sort -V | head -1) == 0.57.0 ]] ||
  die "Hyprland $version is too old; the frosted blur needs 0.57 (Omarchy 4.6.1)"
[[ ! -d $HOME/.local/state/apollo-theme ]] ||
  die "Apollo is still installed. Remove it first: git show 270276c:uninstall.sh | bash"

# ------------------------------------------------------------------ backup --
if [[ ! -f $BACKUP/.done ]]; then
  say "Saving your current settings to $BACKUP"
  mkdir -p "$BACKUP"
  cp "$SHELL_JSON" "$BACKUP/shell.json"
  cp "$HOME/.local/state/omarchy/current/theme.name" "$BACKUP/theme" 2>/dev/null || true
  omarchy dock visibility >"$BACKUP/dock" 2>/dev/null || true
  omarchy hyprland window transparency >"$BACKUP/transparency" 2>/dev/null || true
  omarchy hyprland corners >"$BACKUP/corners" 2>/dev/null || true
  gsettings get org.gnome.desktop.interface font-name >"$BACKUP/gtk-font" 2>/dev/null || true
  touch "$BACKUP/.done"
fi

# -------------------------------------------------------------------- font --
if ! fc-list :family=Inter | grep -q .; then
  say "Installing the Inter font"
  sudo pacman -S --needed --noconfirm inter-font
fi
install -Dm644 "$REPO/fonts/60-sea-glass.conf" "$FONT_RULE"
fc-cache
gsettings set org.gnome.desktop.interface font-name 'Inter 11' 2>/dev/null || true

# ------------------------------------------------------------------- theme --
say "Installing the theme"
mkdir -p "$THEME_DIR"
cp -r "$REPO"/theme/. "$THEME_DIR/"

# Hyprland loads a file in this folder instead of its built-in shader of the same
# name. It is not documented, so --glass frost goes back to what Hyprland has.
if [[ $(glass) == own && -f $SHADER ]] && ! our_shader; then
  say "You have your own $SHADER, so the glass is Hyprland's frost"
  own=false
elif [[ $(glass) == own ]]; then
  own=true
  mkdir -p "$(dirname "$SHADER")"
  scale=$(hyprctl monitors -j | jq -r 'map(.scale) | max // 1')
  tomls=("$THEME_DIR/shell.toml")
  [[ ! -f $HOME/.config/omarchy/shell.toml ]] || tomls+=("$HOME/.config/omarchy/shell.toml")
  "$REPO/shaders/build" hyprland "$scale" "${tomls[@]}" >"$SHADER.new"
  mv "$SHADER.new" "$SHADER"
else
  own=false
  if our_shader; then rm "$SHADER"; fi
fi
if [[ $own == false ]]; then
  # Frost lets white pages through as they are, so it needs a denser glass.
  sed -i 's/^local own_glass = true$/local own_glass = false/' "$THEME_DIR/hyprland.lua"
  sed -i -E 's/^light = .*/light = 0/; s/^(background-alpha = )0\.46$/\10.6/' "$THEME_DIR/shell.toml"
  sed -i 's/^alpha=0\.52$/alpha=0.66/' "$THEME_DIR/foot.ini"
fi

# Your own looknfeel.lua loads after the theme and would win.
if [[ -f $LOOKNFEEL ]]; then
  sed -i -E 's/^(\s*)((gaps_in|gaps_out|border_size|rounding|rounding_power)\s*=.*)$/\1-- seaglass: \2/' "$LOOKNFEEL"
fi
omarchy hyprland window transparency opaque >/dev/null
omarchy hyprland corners theme >/dev/null

# ----------------------------------------------------------------- plugins --
say "Installing the shell plugins"
mkdir -p "$PLUGIN_DIR"
for p in $(plugins); do
  rm -rf "${PLUGIN_DIR:?}/$p"
  cp -r "$REPO/plugins/$p" "$PLUGIN_DIR/$p"
  omarchy plugin validate "$PLUGIN_DIR/$p" >/dev/null || die "plugin $p is not valid for this Omarchy version"
  omarchy plugin enable "$p" >/dev/null
done

# The dock reads its pins from shell.json. Until you pin something they are only
# in Omarchy's defaults, so write them down once.
if ! jq -e '.dock.pinned' "$SHELL_JSON" >/dev/null; then
  mapfile -t pins < <(omarchy dock pinned)
  (( ${#pins[@]} == 0 )) || omarchy dock pinned "${pins[@]}" >/dev/null
fi

# The theme makes the "opaque" bar fully clear, so its icons stay white; the
# "clear" setting would pick their colour from the wallpaper. The dock replaces
# both Omarchy's own dock and the bar's workspace switcher.
tmp=$(mktemp)
jq '.bar.background = "opaque"
  | .bar.layout |= with_entries(.value |= if type == "array" then map(select(.id != "omarchy.workspaces")) else . end)' \
  "$SHELL_JSON" >"$tmp"
cat "$tmp" >"$SHELL_JSON"
rm "$tmp"
omarchy dock visibility off >/dev/null

# ------------------------------------------------------------- lock screen --
# Before Omarchy's shell is touched for anything else, and on its own, because a lock
# screen has to work: these files only draw, over Omarchy's own lock, which stays.
if ! diff -rq "$REPO/shell/lock" "$FACE" >/dev/null 2>&1 || ! cmp -s "$REPO/shell/lock-face" "$LOCK" || ! "$LOCK" check; then
  say "Adding our lock screen on top of Omarchy's own (needs sudo)"
  sudo rm -rf "$FACE" &&
    sudo install -d "$FACE" &&
    sudo install -m644 "$REPO"/shell/lock/* "$FACE/" &&
    sudo install -Dm755 "$REPO/shell/lock-face" "$LOCK" &&
    sudo "$LOCK" apply || say "Skipped: you keep Omarchy's own lock screen"
fi

# ------------------------------------------------------- Omarchy's own shell --
# Omarchy draws the launcher, menus and dropdowns itself, so the light on them
# is a small addition to its own card component. The shade of small headings and
# of hovered buttons, and the roundness of switches, are small edits where they are
# fixed. No other system files are changed; a pacman
# hook does both again after an Omarchy update.
if ! cmp -s "$REPO/shell/inset-glow" "$GLOW" || ! cmp -s "$REPO/shell/sea-glass.hook" "$HOOK" || ! "$GLOW" check ||
  ! cmp -s "$REPO/shell/soft-text" "$TEXT" || ! "$TEXT" check || ! cmp -s "$REPO/shell/card.frag.qsb" "$CARD"; then
  say "Adding the light, lighter small headings, calm hovers, squarer switches and an opening animation to Omarchy's shell (needs sudo)"
  sudo install -Dm644 "$REPO/shell/card.frag.qsb" "$CARD" &&
    sudo install -Dm755 "$REPO/shell/inset-glow" "$GLOW" &&
    sudo install -Dm644 "$REPO/shell/sea-glass.hook" "$HOOK" &&
    sudo "$GLOW" apply || say "Skipped: the launcher, dropdowns and dock get the glass without the light"
  sudo install -Dm755 "$REPO/shell/soft-text" "$TEXT" && sudo "$TEXT" apply ||
    say "Skipped: small headings, hovers and switches stay as Omarchy made them"
fi

# -------------------------------------------------------------------- apps --
# An app lives in apps/<name>/ and brings its own install.sh.
for app in "$REPO"/apps/*/install.sh; do
  [[ -f $app ]] || continue
  say "Installing $(basename "$(dirname "$app")")"
  bash "$app"
done

# ------------------------------------------------------------------- icons --
# Before the theme is set, which draws the icons in its colors.
say "Installing the icons"
bash "$REPO/icons/install.sh" || say "Skipped: the apps keep the icons they had"

# ------------------------------------------------------------------- apply --
say "Applying"
# Setting the theme you already have moves Omarchy on to the next wallpaper. An
# update should keep the one you chose.
[[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) != sea-glass ]] ||
  export OMARCHY_THEME_SKIP_BACKGROUND=1
omarchy theme set "Sea Glass"
hyprctl reloadshaders >/dev/null || true
omarchy restart shell >/dev/null
say "Done. Log out and in once, so the launcher and menus pick up Inter."
say "Check the result with ./install.sh --check"
