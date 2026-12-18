#!/usr/bin/env bash
# Install the Apollo theme for Omarchy 4.x (Hyprland + omarchy-shell).
#
#   ./install.sh --video ~/Videos/aerial.mp4     first install, with a wallpaper video
#   ./install.sh                                 re-run / update (keeps the video link)
#   ./install.sh --yes                           don't ask before downloading Inter
#
# Idempotent: running it again updates the files and leaves your settings as
# Apollo wants them. The first run saves what it changes to
#   ~/.local/state/apollo-theme/backup/
# which uninstall.sh restores. Nothing in /usr/share/omarchy is touched.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR="$HOME/.config/omarchy/themes/apollo"
PLUGIN_DIR="$HOME/.config/omarchy/plugins"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
LOOKNFEEL="$HOME/.config/hypr/looknfeel.lua"
DATA_DIR="$HOME/.local/share/apollo-theme"
STATE_DIR="$HOME/.local/state/apollo-theme"
BACKUP="$STATE_DIR/backup"
UNIT_DIR="$HOME/.config/systemd/user"
PLUGINS=(apollo.desktop apollo.menubar apollo.clock apollo.dock)

VIDEO=""
YES=0
while (($#)); do
  case $1 in
    --video) VIDEO="$2"; shift 2 ;;
    --yes|-y) YES=1; shift ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
need() { command -v "$1" >/dev/null || { echo "missing: $1" >&2; exit 1; }; }
for c in omarchy jq hyprctl systemctl ffmpeg curl unzip; do need "$c"; done
[[ -f $SHELL_JSON ]] || { echo "no $SHELL_JSON: is this Omarchy 4.x?" >&2; exit 1; }

# ---------------------------------------------------------------- backups --
if [[ ! -f $BACKUP/.done ]]; then
  say "Saving your current settings to $BACKUP"
  mkdir -p "$BACKUP"
  cp -a "$SHELL_JSON" "$BACKUP/shell.json"
  [[ -f $LOOKNFEEL ]] && cp -a "$LOOKNFEEL" "$BACKUP/looknfeel.lua"
  cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null > "$BACKUP/theme.name" || true
  omarchy dock visibility 2>/dev/null > "$BACKUP/dock-visibility" || true
  omarchy hyprland window transparency 2>/dev/null > "$BACKUP/window-transparency" || true
  omarchy hyprland corners 2>/dev/null > "$BACKUP/corners" || true
  touch "$BACKUP/.done"
fi

# ------------------------------------------------------------------ Inter --
if ! fc-list :family=Inter style | grep -q Bold; then
  if ((YES == 0)); then
    read -r -p "Inter is not installed. Download it from github.com/rsms/inter into ~/.local/share/fonts? [y/N] " a
    [[ $a == [yY]* ]] || { echo "Inter is required; stopping." >&2; exit 1; }
  fi
  say "Installing Inter (static weights) into ~/.local/share/fonts/Inter"
  tmp=$(mktemp -d)
  url=$(curl -fsSL https://api.github.com/repos/rsms/inter/releases/latest | jq -r '.assets[] | select(.name|test("^Inter-.*\\.zip$")) | .browser_download_url' | head -1)
  curl -fsSL -o "$tmp/inter.zip" "$url"
  unzip -q "$tmp/inter.zip" -d "$tmp/x"
  mkdir -p "$HOME/.local/share/fonts/Inter"
  cp "$tmp"/x/extras/ttf/Inter-{Regular,Italic,Medium,SemiBold,Bold}.ttf "$tmp/x/LICENSE.txt" "$HOME/.local/share/fonts/Inter/"
  rm -rf "$tmp"
  fc-cache -f "$HOME/.local/share/fonts" >/dev/null
fi

# ------------------------------------------------------------------ theme --
say "Installing the theme to $THEME_DIR"
mkdir -p "$THEME_DIR/backgrounds"
cp "$REPO"/theme/{colors.toml,hyprland.lua,shell.toml} "$THEME_DIR/"
if [[ -n $VIDEO ]]; then
  VIDEO="$(realpath "$VIDEO")"
  [[ -f $VIDEO ]] || { echo "no such video: $VIDEO" >&2; exit 1; }
  find "$THEME_DIR/backgrounds" -maxdepth 1 -name '1-*' -delete
  ln -sfn "$VIDEO" "$THEME_DIR/backgrounds/1-aerial.${VIDEO##*.}"
  # Two stills from the video: the fallback backgrounds and theme previews.
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$VIDEO" | cut -d. -f1)
  dur=${dur:-10}
  ffmpeg -v error -y -ss $((dur / 2)) -i "$VIDEO" -frames:v 1 -q:v 3 "$THEME_DIR/backgrounds/2-aerial-still.jpg"
  ffmpeg -v error -y -ss $((dur * 5 / 6)) -i "$VIDEO" -frames:v 1 -q:v 3 "$THEME_DIR/backgrounds/3-aerial-still.jpg"
fi
if ! compgen -G "$THEME_DIR/backgrounds/1-*" >/dev/null; then
  echo "No wallpaper yet: run again with --video /path/to/video.mp4" >&2
  exit 1
fi

# ---------------------------------------------------------------- plugins --
say "Installing shell plugins"
mkdir -p "$PLUGIN_DIR"
for p in "${PLUGINS[@]}"; do
  rm -rf "${PLUGIN_DIR:?}/$p"
  cp -r "$REPO/plugins/$p" "$PLUGIN_DIR/$p"
  omarchy plugin validate "$PLUGIN_DIR/$p" >/dev/null
done
for p in "${PLUGINS[@]}"; do omarchy plugin enable "$p" >/dev/null; done

# Bar: clear (the theme makes "opaque" fully transparent), menu bar on the
# left instead of the Omarchy logo and the workspace switcher, no centre
# clock (the Apollo clock sits at the far right), Dutch labels as designed.
say "Arranging the bar and turning the native dock off"
tmp=$(mktemp)
jq '
  .bar.background = "opaque"
  | .bar.layout.left = [{"id":"apollo.menubar","language":"nl"}]
  | .bar.layout |= with_entries(.value |= (if type == "array" then map(select(.id != "omarchy.clock" and .id != "omarchy.workspaces" and .id != "omarchy.menu" and .id != "apollo.clock" and .id != "apollo.menubar")) else . end))
  | .bar.layout.left = [{"id":"apollo.menubar","language":"nl"}]
  | .bar.layout.right = ((.bar.layout.right // []) + [{"id":"apollo.clock","locale":"nl-NL"}])
  | .plugins = ((.plugins // []) | map(select(.id != "apollo.dock")) + [{"id":"apollo.dock","language":"nl"}])
' "$SHELL_JSON" > "$tmp" && mv "$tmp" "$SHELL_JSON"
omarchy dock visibility off >/dev/null

# Hyprland: a gaps_in in your own looknfeel.lua would override the theme's.
if [[ -f $LOOKNFEEL ]] && grep -qE '^\s*gaps_in\s*=' "$LOOKNFEEL"; then
  say "Letting the theme set gaps_in (commenting it out in looknfeel.lua)"
  sed -i -E 's/^(\s*)(gaps_in\s*=.*)$/\1-- apollo: \2/' "$LOOKNFEEL"
fi
omarchy hyprland window transparency glassy >/dev/null
omarchy hyprland corners theme >/dev/null

# -------------------------------------------------------------- wallpaper --
say "Installing the wallpaper daemon"
mkdir -p "$DATA_DIR" "$UNIT_DIR/owed.service.d"
install -m 755 "$REPO/wallpaper/apollo-wallpaperd" "$DATA_DIR/apollo-wallpaperd"
cp "$REPO/wallpaper/apollo-wallpaperd.service" "$UNIT_DIR/"
cp "$REPO/wallpaper/owed-apollo.conf" "$UNIT_DIR/owed.service.d/apollo.conf"
mkdir -p "$HOME/.config/apollo-theme"
[[ -f $HOME/.config/apollo-theme/wallpaper.toml ]] || cp "$REPO/wallpaper/wallpaper.toml" "$HOME/.config/apollo-theme/wallpaper.toml"
systemctl --user daemon-reload
systemctl --user restart owed.service
systemctl --user enable --now apollo-wallpaperd.service >/dev/null 2>&1
systemctl --user restart apollo-wallpaperd.service

# ------------------------------------------------------------------ apply --
say "Applying the theme"
omarchy theme set "Apollo"
# Omarchy remembers a background per theme; start on the video.
omarchy theme bg set "$(compgen -G "$THEME_DIR/backgrounds/1-*" | head -1)" >/dev/null 2>&1 || true
# The shell does not hot-reload plugin code, so start it fresh.
omarchy-restart-shell >/dev/null 2>&1 || true

say "Done. Inter for the Omarchy menu takes effect after your next login."
