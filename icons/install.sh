#!/usr/bin/env bash
# Install or update the Sea Glass icon set and put it in use. The main install.sh
# runs this; run it on its own to try another style.
#
#   icons/install.sh [tile|loose|glass]    without a style: the one in use, or tile
#   icons/install.sh --check               change nothing; report what is in place
#
# Omarchy has icon sets of its own (`omarchy icons`): a folder of drawings, each
# named after the Icon= of the app it is for. The dock, launcher and
# notifications all use the set that is chosen.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETS="${HOME:?}/.config/omarchy/icons"
CHOICE="$HOME/.config/sea-glass/icons"
BACKUP="$HOME/.local/state/sea-glass/backup/icons"
PAPERCRAFT="${OMARCHY_PATH:-/usr/share/omarchy}/icons/papercraft"

if [[ ${1:-} == --check ]]; then
  [[ $(omarchy icons current --id) == sea-glass && -f $SETS/sea-glass/omarchy-browser.svg ]]
  exit
fi
style=${1:-$(cat "$CHOICE" 2>/dev/null || echo tile)}
[[ $style =~ ^[a-z]+$ && -f $HERE/$style/files.svg ]] || { echo "error: no icon style $style" >&2; exit 1; }
[[ -d $PAPERCRAFT ]] || { echo "error: this Omarchy has no icon sets" >&2; exit 1; }

# The set you had, for uninstall.sh. Never our own.
current=$(omarchy icons current --id)
if [[ ! -f $BACKUP && $current != sea-glass ]]; then
  mkdir -p "${BACKUP%/*}"
  echo "$current" >"$BACKUP"
fi
mkdir -p "${CHOICE%/*}" "$SETS"
echo "$style" >"$CHOICE"

# Built beside the old set and swapped in whole.
new=$(mktemp -d "$HOME/.config/omarchy/.sea-glass-icons.XXXXXX")
trap 'rm -rf "${new:?}"' EXIT

# The Icon= of a desktop entry.
icon_of() {
  local dir
  for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" /usr/local/share /usr/share; do
    [[ -n $1 && -f $dir/applications/$1 ]] || continue
    sed -n 's/^Icon=//p' "$dir/applications/$1" | head -1
    return
  done
}

# use <drawing> <icon name>...
use() {
  local drawing=$1 name
  shift
  for name in "$@"; do
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || continue
    cp "$HERE/$style/$drawing.svg" "$new/$name.svg"
  done
}

# Omarchy's dock opens the browser and terminal through its own entries. The
# window that opens belongs to the real app, so that one gets the same icon.
use files folio
browser=$(icon_of "$(omarchy-cmd-default-browser 2>/dev/null || true)")
use browser omarchy-browser ${browser:+"$browser"}
case $(omarchy default terminal 2>/dev/null || true) in
  alacritty) terminal=Alacritty ;;
  ghostty) terminal=com.mitchellh.ghostty ;;
  kitty) terminal=kitty ;;
  *) terminal=foot ;;
esac
use terminal omarchy-terminal "$terminal"

# Apps we have not drawn yet keep Omarchy's own drawing, in this theme's colors.
# As links, so they follow Omarchy's updates.
for icon in "$PAPERCRAFT"/*.svg.tpl; do
  name=$(basename "$icon")
  [[ -e $new/${name%.tpl} ]] || ln -s "$icon" "$new/$name"
done

chmod 755 "$new"
rm -rf "${SETS:?}/sea-glass"
mv "$new" "$SETS/sea-glass"
omarchy icons set sea-glass
