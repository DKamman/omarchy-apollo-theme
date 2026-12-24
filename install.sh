#!/usr/bin/env bash
# Install or update everything in this repo: the theme, the shell plugins, the
# UI font, and later the apps. Safe to run again.
#
#   ./install.sh           install or update
#   ./install.sh --check   change nothing; report what is and isn't in place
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
HOOK=/etc/pacman.d/hooks/sea-glass.hook
BACKUP="$HOME/.local/state/sea-glass/backup"

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

hyprland_version() { hyprctl version -j | jq -r .version; }
plugins() { for m in "$REPO"/plugins/*/manifest.json; do basename "$(dirname "$m")"; done; }

check() {
  local ok=0 p
  report() { if "${@:2}" >/dev/null 2>&1; then echo "ok       $1"; else echo "MISSING  $1"; ok=1; fi; }
  echo "Hyprland $(hyprland_version)"
  report "theme files" test -f "$THEME_DIR/hyprland.lua"
  report "font Inter" sh -c 'fc-list :family=Inter | grep -q .'
  report "font rule for the shell" test -f "$FONT_RULE"
  report "inset glow on the launcher and dropdowns" "$GLOW" check
  report "inset glow returns after updates" test -f "$HOOK"
  for p in $(plugins); do
    report "plugin $p installed" omarchy plugin validate "$PLUGIN_DIR/$p"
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
  -h | --help) sed -n '2,8p' "$0"; exit ;;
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

# --------------------------------------------------------------- inset glow --
# Omarchy draws the launcher, menus and dropdowns itself, so the glow on them
# is a small addition to its own card component, and the shade of small headings
# a small edit where it is fixed. No other system files are changed; a pacman
# hook does both again after an Omarchy update.
if ! cmp -s "$REPO/shell/inset-glow" "$GLOW" || ! cmp -s "$REPO/shell/sea-glass.hook" "$HOOK" || ! "$GLOW" check ||
  ! cmp -s "$REPO/shell/soft-text" "$TEXT" || ! "$TEXT" check; then
  say "Adding the inset glow and lighter small headings to Omarchy's shell (needs sudo)"
  sudo install -Dm755 "$REPO/shell/inset-glow" "$GLOW" &&
    sudo install -Dm644 "$REPO/shell/sea-glass.hook" "$HOOK" &&
    sudo "$GLOW" apply || say "Skipped: the launcher and dropdowns get the glass without the inset glow"
  sudo install -Dm755 "$REPO/shell/soft-text" "$TEXT" && sudo "$TEXT" apply ||
    say "Skipped: small headings keep Omarchy's own grey"
fi

# -------------------------------------------------------------------- apps --
# An app lives in apps/<name>/ and brings its own install.sh.
for app in "$REPO"/apps/*/install.sh; do
  [[ -f $app ]] || continue
  say "Installing $(basename "$(dirname "$app")")"
  bash "$app"
done

# ------------------------------------------------------------------- apply --
say "Applying"
omarchy theme set "Sea Glass"
omarchy restart shell >/dev/null
say "Done. Log out and in once, so the launcher and menus pick up Inter."
say "Check the result with ./install.sh --check"
