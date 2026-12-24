import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A pane of the same glass as Omarchy's own cards: their color, their rim, and
// the light shell/inset-glow adds to them.
BorderSurface {
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.foreground, 1, "border-alpha")
}
