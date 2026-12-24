.pragma library

// Which windows to open again on one monitor, back to front, in its coordinates.
// clients are Hyprland's own descriptions, as in `hyprctl clients -j`.
function windowsOn(clients, monitor) {
  if (!monitor) return []
  return clients.filter(c => c && c.at && c.size && c.size[0] > 0 && c.size[1] > 0 && c.mapped !== false && !c.hidden
      && (c.pinned ? c.monitor === monitor.id : !!c.workspace && c.workspace.id === monitor.workspaceId))
    .map(c => ({
      address: String(c.address).replace(/^0x/, ""),
      x: c.at[0] - monitor.x,
      y: c.at[1] - monitor.y,
      width: c.size[0],
      height: c.size[1],
      fullscreen: c.fullscreen >= 2,
      layer: c.fullscreen > 0 ? 1 : c.floating ? 2 : 0,
      age: c.focusHistoryID === undefined ? 0 : c.focusHistoryID
    }))
    // Floating windows lie over tiled ones, and the last used lies on top.
    .sort((a, b) => a.layer - b.layer || b.age - a.age)
}
