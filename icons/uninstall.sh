#!/usr/bin/env bash
# Go back to the icon set that was in use before icons/install.sh.
set -euo pipefail

BACKUP="${HOME:?}/.local/state/sea-glass/backup/icons"
previous=$(cat "$BACKUP" 2>/dev/null || echo papercraft)

if [[ $(omarchy icons current --id) == sea-glass ]]; then
  omarchy icons set "$previous" || omarchy icons set papercraft
fi
rm -rf "${HOME:?}/.config/omarchy/icons/sea-glass"
rm -f "${HOME:?}/.config/sea-glass/icons" "${BACKUP:?}"
