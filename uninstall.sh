#!/usr/bin/env bash
# Remove the Apollo theme and put back what install.sh changed.
#
#   ./uninstall.sh            restore settings, remove plugins, daemon and theme
#   ./uninstall.sh --keep-theme   leave ~/.config/omarchy/themes/apollo in place
#
# Restores from ~/.local/state/apollo-theme/backup/ (written by the first
# install). Inter stays installed in ~/.local/share/fonts/Inter; delete that
# folder yourself if you want it gone. Safe to run more than once.
set -uo pipefail

THEME_DIR="$HOME/.config/omarchy/themes/apollo"
PLUGIN_DIR="$HOME/.config/omarchy/plugins"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
LOOKNFEEL="$HOME/.config/hypr/looknfeel.lua"
DATA_DIR="$HOME/.local/share/apollo-theme"
STATE_DIR="$HOME/.local/state/apollo-theme"
BACKUP="$STATE_DIR/backup"
UNIT_DIR="$HOME/.config/systemd/user"
PLUGINS=(apollo.desktop apollo.menubar apollo.clock apollo.dock)
KEEP_THEME=0
[[ ${1:-} == --keep-theme ]] && KEEP_THEME=1

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
read_backup() { [[ -s $BACKUP/$1 ]] && tr -d '[:space:]' < "$BACKUP/$1"; }

say "Stopping the wallpaper daemon"
systemctl --user disable --now apollo-wallpaperd.service >/dev/null 2>&1
rm -f "$UNIT_DIR/apollo-wallpaperd.service" "$UNIT_DIR/owed.service.d/apollo.conf"
rmdir "$UNIT_DIR/owed.service.d" 2>/dev/null
systemctl --user daemon-reload
systemctl --user restart owed.service >/dev/null 2>&1
rm -rf "$DATA_DIR"

say "Removing the shell plugins"
for p in "${PLUGINS[@]}"; do omarchy plugin disable "$p" >/dev/null 2>&1; rm -rf "${PLUGIN_DIR:?}/$p"; done

if [[ -f $BACKUP/shell.json ]]; then
  say "Restoring shell.json (bar, dock, plugin settings)"
  cp -a "$BACKUP/shell.json" "$SHELL_JSON"
fi
v=$(read_backup dock-visibility); [[ -n $v ]] && omarchy dock visibility "$v" >/dev/null 2>&1

if [[ -f $BACKUP/looknfeel.lua ]]; then
  say "Restoring hypr/looknfeel.lua"
  cp -a "$BACKUP/looknfeel.lua" "$LOOKNFEEL"
elif [[ -f $LOOKNFEEL ]]; then
  sed -i -E 's/^(\s*)-- apollo: (gaps_in\s*=.*)$/\1\2/' "$LOOKNFEEL"
fi
v=$(read_backup window-transparency); [[ -n $v ]] && omarchy hyprland window transparency "$v" >/dev/null 2>&1
v=$(read_backup corners); [[ -n $v ]] && omarchy hyprland corners "$v" >/dev/null 2>&1

prev=""
[[ -s $BACKUP/theme.name ]] && prev=$(head -1 "$BACKUP/theme.name")
if [[ -n $prev && $prev != "Apollo" ]]; then
  say "Switching back to the theme \"$prev\""
  omarchy theme set "$prev"
else
  say "Switching to the default theme (Tokyo Night)"
  omarchy theme set "Tokyo Night"
fi
((KEEP_THEME)) || rm -rf "$THEME_DIR"

omarchy-restart-shell >/dev/null 2>&1 || true
rm -rf "$STATE_DIR"
say "Apollo removed."
